use crate::chroot::{chroot_shell_cmd, ensure_mounted, run_su};
use crate::types::{CustomizationsSnapshot, MarketplacePluginInfo};
use anyhow::{anyhow, bail, Context, Result};
use serde_json::{json, Value};
use std::collections::HashMap;
use std::net::TcpListener;
use std::process::Stdio;
use std::sync::{Arc, OnceLock};
use std::time::{Duration, Instant};
use tokio::net::TcpStream;
use tokio::process::{Child, Command};
use tokio::sync::Mutex;
use tracing::{info, warn};

static MARKETPLACE_CACHE: OnceLock<Mutex<Option<(Instant, Vec<MarketplacePluginInfo>)>>> =
    OnceLock::new();

fn marketplace_cache() -> &'static Mutex<Option<(Instant, Vec<MarketplacePluginInfo>)>> {
    MARKETPLACE_CACHE.get_or_init(|| Mutex::new(None))
}

pub fn escape_sh_single(s: &str) -> String {
    s.replace('\'', "'\\''")
}

pub fn encode_base64(input: &[u8]) -> String {
    const TABLE: &[u8; 64] = b"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    let mut out = String::with_capacity((input.len() + 2) / 3 * 4);
    for chunk in input.chunks(3) {
        let b0 = chunk[0] as usize;
        let b1 = if chunk.len() > 1 { chunk[1] as usize } else { 0 };
        let b2 = if chunk.len() > 2 { chunk[2] as usize } else { 0 };
        out.push(TABLE[(b0 >> 2) & 0x3f] as char);
        out.push(TABLE[((b0 << 4) | (b1 >> 4)) & 0x3f] as char);
        if chunk.len() > 1 {
            out.push(TABLE[((b1 << 2) | (b2 >> 6)) & 0x3f] as char);
        } else {
            out.push('=');
        }
        if chunk.len() > 2 {
            out.push(TABLE[b2 & 0x3f] as char);
        } else {
            out.push('=');
        }
    }
    out
}

pub fn decode_base64(input: &str) -> Option<Vec<u8>> {
    fn val(b: u8) -> Option<u8> {
        match b {
            b'A'..=b'Z' => Some(b - b'A'),
            b'a'..=b'z' => Some(b - b'a' + 26),
            b'0'..=b'9' => Some(b - b'0' + 52),
            b'+' => Some(62),
            b'/' => Some(63),
            _ => None,
        }
    }
    let clean: Vec<u8> = input.bytes().filter(|b| !b.is_ascii_whitespace()).collect();
    if clean.len() % 4 != 0 {
        return None;
    }
    let mut out = Vec::with_capacity(clean.len() * 3 / 4);
    for chunk in clean.chunks(4) {
        let a = val(chunk[0])?;
        let b = val(chunk[1])?;
        out.push((a << 2) | (b >> 4));
        if chunk[2] != b'=' {
            let c = val(chunk[2])?;
            out.push((b << 4) | (c >> 2));
            if chunk[3] != b'=' {
                let d = val(chunk[3])?;
                out.push((c << 6) | d);
            }
        }
    }
    Some(out)
}

/// Run an embedded Python 3 script inside chroot via stdin-piped base64, passing `args` as argv[1..].
pub async fn run_chroot_python(rootfs: &str, script: &str, args: &[&str]) -> Result<String> {
    ensure_mounted(rootfs).await?;
    let b64 = encode_base64(script.as_bytes());
    let mut quoted_args = String::new();
    for a in args {
        quoted_args.push_str(" '");
        quoted_args.push_str(&escape_sh_single(a));
        quoted_args.push('\'');
    }
    let inner = format!(
        "if ! command -v python3 >/dev/null 2>&1; then echo '__NO_PYTHON3__'; exit 127; fi; \
         TMP_PY=$(mktemp /tmp/agy_py.XXXXXX); \
         printf '%s' '{b64}' | base64 -d > \"$TMP_PY\"; \
         python3 \"$TMP_PY\"{quoted_args}; \
         RC=$?; rm -f \"$TMP_PY\"; exit $RC"
    );
    let cmd = chroot_shell_cmd(rootfs, &inner);
    let (ok, out) = run_su(&cmd).await?;
    if out.contains("__NO_PYTHON3__") {
        bail!("python3 未安装在 Chroot 中，请先执行 apt update && apt install -y python3");
    }
    if !ok {
        bail!("python helper failed: {out}");
    }
    Ok(out)
}

const SCAN_CUSTOMIZATIONS_PY: &str = r#"
import base64
import json
import os
import re
import sys

workspace = sys.argv[1] if len(sys.argv) > 1 else "/sdcard"

def strip_jsonc(text):
    out = []
    i = 0
    n = len(text)
    in_str = False
    esc = False
    while i < n:
        ch = text[i]
        if in_str:
            out.append(ch)
            if esc:
                esc = False
            elif ch == "\\":
                esc = True
            elif ch == '"':
                in_str = False
            i += 1
        else:
            if ch == '"':
                in_str = True
                out.append(ch)
                i += 1
            elif ch == "/" and i + 1 < n and text[i + 1] == "/":
                i += 2
                while i < n and text[i] != "\n":
                    i += 1
            elif ch == "/" and i + 1 < n and text[i + 1] == "*":
                i += 2
                while i + 1 < n and not (text[i] == "*" and text[i + 1] == "/"):
                    i += 1
                i += 2
            else:
                out.append(ch)
                i += 1
    cleaned = "".join(out)
    # Remove trailing commas outside strings
    res = []
    in_str = False
    esc = False
    j = 0
    m = len(cleaned)
    while j < m:
        ch = cleaned[j]
        if in_str:
            res.append(ch)
            if esc:
                esc = False
            elif ch == "\\":
                esc = True
            elif ch == '"':
                in_str = False
            j += 1
        else:
            if ch == '"':
                in_str = True
                res.append(ch)
                j += 1
            elif ch == ",":
                k = j + 1
                while k < m and cleaned[k] in " \t\r\n":
                    k += 1
                if k < m and cleaned[k] in "]}":
                    j += 1
                    continue
                res.append(ch)
                j += 1
            else:
                res.append(ch)
                j += 1
    return "".join(res)

def read_json(path, default=None):
    try:
        with open(path, "r", encoding="utf-8", errors="replace") as f:
            raw = f.read()
        if not raw.strip():
            return default
        return json.loads(strip_jsonc(raw))
    except Exception:
        return default

def read_text(path, max_bytes=32768):
    try:
        with open(path, "rb") as f:
            data = f.read(max_bytes)
        return data.decode("utf-8", errors="replace")
    except Exception:
        return ""

def parse_frontmatter(text):
    meta = {}
    if not text.startswith("---"):
        return meta
    lines = text.splitlines()
    if len(lines) < 3:
        return meta
    end_idx = None
    for idx in range(1, len(lines)):
        if lines[idx].strip() == "---":
            end_idx = idx
            break
    if end_idx is None:
        return meta
    i = 1
    while i < end_idx:
        line = lines[i]
        if ":" in line and not line.startswith((" ", "\t")):
            key, val = line.split(":", 1)
            key = key.strip()
            val = val.strip()
            if val in (">-", ">", "|-", "|"):
                block = []
                i += 1
                while i < end_idx and (lines[i].startswith((" ", "\t")) or not lines[i].strip()):
                    block.append(lines[i].strip())
                    i += 1
                meta[key] = " ".join([b for b in block if b]).strip()
                continue
            if (val.startswith('"') and val.endswith('"')) or (val.startswith("'") and val.endswith("'")):
                val = val[1:-1]
            meta[key] = val
        i += 1
    return meta

def encode_logo(plugin_dir, logo_rel):
    if not logo_rel or not isinstance(logo_rel, str):
        return ""
    if logo_rel.startswith(("http://", "https://", "/")):
        return ""
    ext = os.path.splitext(logo_rel)[1].lower()
    mime_map = {
        ".svg": "image/svg+xml",
        ".png": "image/png",
        ".jpg": "image/jpeg",
        ".jpeg": "image/jpeg",
        ".webp": "image/webp",
    }
    mime = mime_map.get(ext)
    if not mime:
        return ""
    p = os.path.realpath(os.path.join(plugin_dir, logo_rel))
    root_real = os.path.realpath(plugin_dir)
    if not (p == root_real or p.startswith(root_real + os.sep)):
        return ""
    try:
        if os.path.getsize(p) > 65536:
            return ""
        with open(p, "rb") as f:
            b64 = base64.b64encode(f.read()).decode("ascii")
        return f"data:{mime};base64,{b64}"
    except Exception:
        return ""

def resolve_entry_path(raw_path, dot_dir, ws_root):
    if not raw_path:
        return ""
    if raw_path.startswith("~/"):
        return os.path.expanduser(raw_path)
    if raw_path.startswith("/"):
        return raw_path
    cand1 = os.path.realpath(os.path.join(dot_dir, raw_path))
    if os.path.exists(cand1):
        return cand1
    return os.path.realpath(os.path.join(ws_root, raw_path))

def match_patterns(name, patterns):
    if not patterns:
        return False
    for pat in patterns:
        try:
            if re.fullmatch(pat, name) or re.search(pat, name):
                return True
        except re.error:
            if pat == name:
                return True
    return False

def expand_json_config_dirs(cfg_path, dot_dir, ws_root, visited=None):
    if visited is None:
        visited = set()
    real_cfg = os.path.realpath(cfg_path)
    if real_cfg in visited or not os.path.isfile(real_cfg):
        return []
    visited.add(real_cfg)
    data = read_json(real_cfg, {})
    if not isinstance(data, dict):
        return []
    results = []
    for inh in data.get("inherits", []) or []:
        if not isinstance(inh, dict):
            continue
        p = resolve_entry_path(inh.get("path", ""), dot_dir, ws_root)
        inc = inh.get("include_only") or []
        exc = inh.get("exclude") or []
        for item_dir, item_name in expand_json_config_dirs(p, os.path.dirname(p), ws_root, visited):
            if inc and not match_patterns(item_name, inc):
                continue
            if exc and match_patterns(item_name, exc):
                continue
            results.append((item_dir, item_name))
    for ent in data.get("entries", []) or []:
        if not isinstance(ent, dict):
            continue
        d = resolve_entry_path(ent.get("path", ""), dot_dir, ws_root)
        inc = ent.get("include_only") or []
        exc = ent.get("exclude") or []
        if os.path.isdir(d):
            try:
                for child in sorted(os.listdir(d)):
                    full = os.path.join(d, child)
                    if not os.path.isdir(full):
                        continue
                    if inc and not match_patterns(child, inc):
                        continue
                    if exc and match_patterns(child, exc):
                        continue
                    results.append((full, child))
            except Exception:
                pass
    return results

def scan_skills_in_dir(skills_dir):
    out = []
    if not os.path.isdir(skills_dir):
        return out
    try:
        for child in sorted(os.listdir(skills_dir)):
            full = os.path.join(skills_dir, child)
            md = os.path.join(full, "SKILL.md")
            if not os.path.isfile(md):
                continue
            txt = read_text(md, 16384)
            fm = parse_frontmatter(txt)
            name = (fm.get("name") or child).strip()
            desc = (fm.get("description") or "").strip()
            dsc = str(fm.get("disable-slash-command", "")).lower() in ("true", "1", "yes")
            out.append({
                "name": name,
                "description": desc,
                "path": md,
                "disable_slash_command": dsc,
            })
    except Exception:
        pass
    return out

def scan_rules_in_dir(rules_dir):
    out = []
    if not os.path.isdir(rules_dir):
        return out
    try:
        for child in sorted(os.listdir(rules_dir)):
            full = os.path.join(rules_dir, child)
            if os.path.isfile(full) and child.lower().endswith(".md"):
                out.append({"name": child, "path": full})
    except Exception:
        pass
    return out

def scan_agents_in_dir(agents_dir):
    out = []
    if not os.path.isdir(agents_dir):
        return out
    try:
        for child in sorted(os.listdir(agents_dir)):
            full = os.path.join(agents_dir, child)
            if not (os.path.isfile(full) and child.lower().endswith(".md")):
                continue
            fm = parse_frontmatter(read_text(full, 8192))
            name = (fm.get("name") or os.path.splitext(child)[0]).strip()
            desc = (fm.get("description") or "").strip()
            out.append({"name": name, "description": desc, "path": full})
    except Exception:
        pass
    return out

def parse_mcp_servers(mcp_path, plugin_dir=None):
    data = read_json(mcp_path, {})
    if not isinstance(data, dict):
        return []
    servers = data.get("mcpServers") or data.get("servers") or {}
    if not isinstance(servers, dict):
        return []
    out = []
    for key, cfg in servers.items():
        if not isinstance(cfg, dict):
            continue
        cmd = str(cfg.get("command") or "")
        args = [str(a) for a in (cfg.get("args") or []) if a is not None]
        url = str(cfg.get("serverUrl") or cfg.get("url") or cfg.get("httpUrl") or "")
        disabled = bool(cfg.get("disabled", False))
        env = cfg.get("env") or {}
        env_keys = list(env.keys()) if isinstance(env, dict) else []
        missing = []
        if isinstance(env, dict):
            for ek, ev in env.items():
                evs = "" if ev is None else str(ev)
                if evs.strip() == "" or re.match(r"^\$\{[A-Za-z0-9_]+\}$", evs.strip()):
                    missing.append(str(ek))
        req_auth = bool(missing) or bool(cfg.get("oauth")) or bool(cfg.get("auth")) or bool(cfg.get("requiresAuth"))
        srv_name = f"{plugin_dir}_{key}" if plugin_dir else key
        out.append({
            "key": key,
            "server_name": srv_name,
            "command": cmd,
            "args": args,
            "url": url,
            "disabled": disabled,
            "env_keys": env_keys,
            "missing_env_keys": missing,
            "requires_auth": req_auth,
        })
    return out

def scan_plugin_sidecars(plugin_dir, p_dir_name):
    out = []
    sidecars_root = os.path.join(plugin_dir, "sidecars")
    dirs = []
    if os.path.isdir(sidecars_root):
        for ch in sorted(os.listdir(sidecars_root)):
            full = os.path.join(sidecars_root, ch)
            if os.path.isdir(full):
                dirs.append((full, ch))
    s_cfg = read_json(os.path.join(plugin_dir, "sidecars.json"), None)
    if isinstance(s_cfg, dict):
        for ent in s_cfg.get("entries", []) or []:
            if isinstance(ent, dict) and ent.get("path"):
                p = resolve_entry_path(ent["path"], plugin_dir, plugin_dir)
                if os.path.isdir(p):
                    for ch in sorted(os.listdir(p)):
                        full = os.path.join(p, ch)
                        if os.path.isdir(full):
                            dirs.append((full, ch))
    seen = set()
    for sdir, sname in dirs:
        if sdir in seen:
            continue
        seen.add(sdir)
        sj = read_json(os.path.join(sdir, "sidecar.json"), None)
        if not isinstance(sj, dict):
            continue
        ui_cfg = sj.get("ui_config") or {}
        views_raw = ui_cfg.get("views") or []
        views = []
        for v in views_raw:
            if isinstance(v, dict):
                views.append({
                    "path": str(v.get("path") or "/"),
                    "entrypoint": str(v.get("entrypoint") or ""),
                    "title": str(v.get("title") or sj.get("display_name") or sname),
                })
        out.append({
            "id": f"{p_dir_name}/{sname}",
            "sidecar_dir": sdir,
            "display_name": str(sj.get("display_name") or ui_cfg.get("display_name") or sname),
            "description": str(sj.get("description") or ""),
            "has_web_ui": bool(sj.get("has_web_ui", False)),
            "views": views,
        })
    return out

def read_plugin_manifest(pdir):
    for rel in [
        "plugin.json",
        os.path.join(".antigravity-plugin", "plugin.json"),
        os.path.join(".gemini-plugin", "plugin.json"),
        os.path.join(".claude-plugin", "plugin.json"),
        "gemini-extension.json",
    ]:
        cand = os.path.join(pdir, rel)
        if os.path.isfile(cand):
            data = read_json(cand, None)
            if isinstance(data, dict):
                return data
    return None

config_json = read_json("/root/.gemini/config/config.json", {}) or {}
plugins_state = config_json.get("plugins") or {}
if not isinstance(plugins_state, dict):
    plugins_state = {}

plugin_dirs = []
seen_plugin_paths = set()

def add_plugin_root(root_dir, scope):
    if not os.path.isdir(root_dir):
        return
    try:
        for ch in sorted(os.listdir(root_dir)):
            full = os.path.join(root_dir, ch)
            if os.path.isdir(full):
                real = os.path.realpath(full)
                if real not in seen_plugin_paths:
                    seen_plugin_paths.add(real)
                    plugin_dirs.append((full, ch, scope))
    except Exception:
        pass

add_plugin_root("/root/.gemini/antigravity-cli/builtin/plugins", "builtin")
add_plugin_root("/root/.gemini/config/plugins", "global")
for pfull, pch in expand_json_config_dirs("/root/.gemini/config/plugins.json", "/root/.gemini/config", workspace):
    real = os.path.realpath(pfull)
    if real not in seen_plugin_paths:
        seen_plugin_paths.add(real)
        plugin_dirs.append((pfull, pch, "global"))

ws_agents = os.path.join(workspace, ".agents")
add_plugin_root(os.path.join(ws_agents, "plugins"), "workspace")
for pfull, pch in expand_json_config_dirs(os.path.join(ws_agents, "plugins.json"), ws_agents, workspace):
    real = os.path.realpath(pfull)
    if real not in seen_plugin_paths:
        seen_plugin_paths.add(real)
        plugin_dirs.append((pfull, pch, "workspace"))

plugins_out = []
skills_out = []
rules_out = []

for pdir, dname, scope in plugin_dirs:
    manifest = read_plugin_manifest(pdir)
    if manifest is None:
        continue
    name = str(manifest.get("name") or dname)
    display_name = str(manifest.get("displayName") or manifest.get("display_name") or name)
    desc = str(manifest.get("description") or "")
    disabled_default = bool(manifest.get("disabled", False))
    st_entry = plugins_state.get(dname) or plugins_state.get(name)
    if isinstance(st_entry, dict) and "enabled" in st_entry:
        enabled = bool(st_entry["enabled"])
    else:
        enabled = not disabled_default

    logo_uri = encode_logo(pdir, manifest.get("logo") or manifest.get("icon") or "")
    readme = read_text(os.path.join(pdir, "README.md"), 32768)
    prompts = [str(p).strip() for p in (manifest.get("suggestedPrompts") or []) if str(p).strip()][:3]
    p_skills = scan_skills_in_dir(os.path.join(pdir, "skills"))
    p_rules = scan_rules_in_dir(os.path.join(pdir, "rules"))
    p_agents = scan_agents_in_dir(os.path.join(pdir, "agents"))
    has_hooks = os.path.isfile(os.path.join(pdir, "hooks.json")) or os.path.isfile(os.path.join(pdir, "hooks", "hooks.json"))
    p_mcp = parse_mcp_servers(os.path.join(pdir, "mcp_config.json"), plugin_dir=dname)
    p_sidecars = scan_plugin_sidecars(pdir, dname)

    plugins_out.append({
        "dir": dname,
        "name": name,
        "display_name": display_name,
        "description": desc,
        "path": pdir,
        "scope": scope,
        "enabled": enabled,
        "disabled_by_default": disabled_default,
        "logo_data_uri": logo_uri,
        "readme": readme,
        "suggested_prompts": prompts,
        "skills": p_skills,
        "rules": p_rules,
        "agents": p_agents,
        "has_hooks": has_hooks,
        "mcp_servers": p_mcp,
        "sidecars": p_sidecars,
    })

    if enabled:
        for sk in p_skills:
            skills_out.append({
                "name": sk["name"],
                "description": sk["description"],
                "scope": "plugin",
                "plugin_name": display_name,
                "path": sk["path"],
                "disable_slash_command": sk["disable_slash_command"],
            })
        for rl in p_rules:
            rules_out.append({
                "name": rl["name"],
                "scope": "plugin",
                "plugin_name": display_name,
                "path": rl["path"],
            })

# Standalone skills
for sk in scan_skills_in_dir("/root/.gemini/antigravity-cli/builtin/skills"):
    skills_out.append({**sk, "scope": "builtin", "plugin_name": ""})
for sk in scan_skills_in_dir("/root/.gemini/config/skills"):
    skills_out.append({**sk, "scope": "global", "plugin_name": ""})
for sdir, _ in expand_json_config_dirs("/root/.gemini/config/skills.json", "/root/.gemini/config", workspace):
    md = os.path.join(sdir, "SKILL.md")
    if os.path.isfile(md):
        fm = parse_frontmatter(read_text(md, 16384))
        skills_out.append({
            "name": (fm.get("name") or os.path.basename(sdir)).strip(),
            "description": (fm.get("description") or "").strip(),
            "scope": "global",
            "plugin_name": "",
            "path": md,
            "disable_slash_command": str(fm.get("disable-slash-command", "")).lower() in ("true", "1", "yes"),
        })
for sk in scan_skills_in_dir(os.path.join(ws_agents, "skills")):
    skills_out.append({**sk, "scope": "workspace", "plugin_name": ""})
for sdir, _ in expand_json_config_dirs(os.path.join(ws_agents, "skills.json"), ws_agents, workspace):
    md = os.path.join(sdir, "SKILL.md")
    if os.path.isfile(md):
        fm = parse_frontmatter(read_text(md, 16384))
        skills_out.append({
            "name": (fm.get("name") or os.path.basename(sdir)).strip(),
            "description": (fm.get("description") or "").strip(),
            "scope": "workspace",
            "plugin_name": "",
            "path": md,
            "disable_slash_command": str(fm.get("disable-slash-command", "")).lower() in ("true", "1", "yes"),
        })

# Standalone rules
for rl in scan_rules_in_dir("/root/.gemini/config/rules"):
    rules_out.append({**rl, "scope": "global", "plugin_name": ""})
for rl in scan_rules_in_dir(os.path.join(ws_agents, "rules")):
    rules_out.append({**rl, "scope": "workspace", "plugin_name": ""})
for fname in ("AGENTS.md", "GEMINI.md"):
    fpath = os.path.join(workspace, fname)
    if os.path.isfile(fpath):
        rules_out.append({"name": fname, "scope": "workspace", "plugin_name": "", "path": fpath})

# Standalone MCP servers
mcp_out = []
for m in parse_mcp_servers("/root/.gemini/config/mcp_config.json", plugin_dir=None):
    mcp_out.append({
        "name": m["key"],
        "command": m["command"],
        "args": m["args"],
        "url": m["url"],
        "disabled": m["disabled"],
        "env_keys": m["env_keys"],
    })

print(json.dumps({
    "plugins": plugins_out,
    "skills": skills_out,
    "rules": rules_out,
    "mcp_servers": mcp_out,
}, ensure_ascii=False))
"#;

pub async fn scan_customizations(rootfs: &str, workspace: &str) -> Result<CustomizationsSnapshot> {
    let raw = run_chroot_python(rootfs, SCAN_CUSTOMIZATIONS_PY, &[workspace]).await?;
    let start = raw
        .find('{')
        .ok_or_else(|| anyhow!("invalid JSON from customization scan"))?;
    let snap: CustomizationsSnapshot =
        serde_json::from_str(&raw[start..]).context("parse CustomizationsSnapshot")?;
    Ok(snap)
}

pub async fn fetch_marketplace(
    rootfs: &str,
    force_refresh: bool,
) -> Result<Vec<MarketplacePluginInfo>> {
    if !force_refresh {
        if let Some((ts, cached)) = marketplace_cache().lock().await.as_ref() {
            if ts.elapsed() < Duration::from_secs(1800) && !cached.is_empty() {
                return Ok(cached.clone());
            }
        }
    }

    ensure_mounted(rootfs).await?;
    let cmd = chroot_shell_cmd(
        rootfs,
        "curl -fsSL --max-time 15 'https://antigravity.google/docs/marketplace.md' </dev/null 2>/dev/null",
    );
    let parsed = match run_su(&cmd).await {
        Ok((true, md)) if md.contains("antigravity://") => parse_marketplace_markdown(&md),
        _ => Vec::new(),
    };

    let result = if parsed.is_empty() {
        fallback_marketplace_catalog()
    } else {
        parsed
    };

    *marketplace_cache().lock().await = Some((Instant::now(), result.clone()));
    Ok(result)
}

fn parse_marketplace_markdown(md: &str) -> Vec<MarketplacePluginInfo> {
    let section = if let Some(idx) = md.find("## Browse Marketplace plugins") {
        &md[idx..]
    } else {
        md
    };

    let mut out = Vec::new();
    let mut pending_logo = String::new();
    let mut cur_name: Option<String> = None;
    let mut text_lines: Vec<String> = Vec::new();
    let mut cur_deep_link = String::new();
    let mut cur_guide = String::new();

    let flush = |out: &mut Vec<MarketplacePluginInfo>,
                 name_opt: Option<String>,
                 logo: &str,
                 lines: &[String],
                 deep_link: &str,
                 guide: &str| {
        let Some(name) = name_opt else { return };
        if deep_link.is_empty() {
            return;
        }
        let (marketplace, id) = parse_antigravity_plugin_link(deep_link);
        if id.is_empty() {
            return;
        }
        let publisher = lines.first().cloned().unwrap_or_default();
        let shelf = lines.get(1).cloned().unwrap_or_default();
        let description = if lines.len() >= 3 {
            lines[2..].join(" ")
        } else {
            lines.last().cloned().unwrap_or_default()
        };
        let install_spec = if marketplace.is_empty() {
            id.clone()
        } else {
            format!("{id}@{marketplace}")
        };
        out.push(MarketplacePluginInfo {
            id,
            marketplace,
            install_spec,
            name,
            publisher,
            shelf,
            description,
            logo_url: normalize_doc_url(logo),
            guide_url: normalize_doc_url(guide),
        });
    };

    for raw in section.lines() {
        let line = raw.trim();
        if line.starts_with("## ") && !line.starts_with("## Browse Marketplace plugins") {
            flush(
                &mut out,
                cur_name.take(),
                &pending_logo,
                &text_lines,
                &cur_deep_link,
                &cur_guide,
            );
            break;
        }
        if line.starts_with("![") && line.contains("](") {
            if cur_name.is_some() {
                flush(
                    &mut out,
                    cur_name.take(),
                    &pending_logo,
                    &text_lines,
                    &cur_deep_link,
                    &cur_guide,
                );
                text_lines.clear();
                cur_deep_link.clear();
                cur_guide.clear();
            }
            if let Some(u) = extract_md_link_url(line) {
                pending_logo = u;
            }
            continue;
        }
        if let Some(rest) = line.strip_prefix("### ") {
            if cur_name.is_some() {
                flush(
                    &mut out,
                    cur_name.take(),
                    &pending_logo,
                    &text_lines,
                    &cur_deep_link,
                    &cur_guide,
                );
                pending_logo.clear();
            }
            cur_name = Some(rest.trim().to_string());
            text_lines.clear();
            cur_deep_link.clear();
            cur_guide.clear();
            continue;
        }
        if cur_name.is_none() || line.is_empty() {
            continue;
        }
        if line.contains("antigravity://") {
            if let Some(u) = extract_md_link_url(line) {
                cur_deep_link = u;
            }
            continue;
        }
        if line.starts_with("[Guide]") || line.starts_with("[Docs]") {
            if let Some(u) = extract_md_link_url(line) {
                cur_guide = u;
            }
            continue;
        }
        if !line.starts_with('[') && !line.starts_with("---") {
            text_lines.push(line.to_string());
        }
    }
    flush(
        &mut out,
        cur_name.take(),
        &pending_logo,
        &text_lines,
        &cur_deep_link,
        &cur_guide,
    );
    out
}

fn extract_md_link_url(line: &str) -> Option<String> {
    let start = line.find("](")? + 2;
    let rest = &line[start..];
    let end = rest.find(')')?;
    let inner = rest[..end].trim();
    let url = inner.split_whitespace().next().unwrap_or("");
    if url.is_empty() {
        None
    } else {
        Some(url.to_string())
    }
}

fn normalize_doc_url(url: &str) -> String {
    let u = url.trim();
    if u.starts_with('/') {
        format!("https://antigravity.google{u}")
    } else {
        u.to_string()
    }
}

fn parse_antigravity_plugin_link(url: &str) -> (String, String) {
    // e.g. antigravity://customizations/marketplaces/antigravity-plugins-official/plugins/flutter
    if let Some(idx) = url.find("/marketplaces/") {
        let after = &url[idx + "/marketplaces/".len()..];
        let parts: Vec<&str> = after.split('/').collect();
        if parts.len() >= 3 && parts[1] == "plugins" {
            let id = parts[2].split(&['?', '#'][..]).next().unwrap_or("").to_string();
            return (parts[0].to_string(), id);
        }
    }
    if let Some(idx) = url.find("antigravity://plugin/") {
        let after = &url[idx + "antigravity://plugin/".len()..];
        let id = after.split(&['?', '#'][..]).next().unwrap_or("").to_string();
        return ("antigravity-plugins-official".to_string(), id);
    }
    (String::new(), String::new())
}

fn fallback_marketplace_catalog() -> Vec<MarketplacePluginInfo> {
    let entries = [
        ("chrome-devtools-plugin", "antigravity-plugins-official", "Chrome DevTools", "Google", "Build with Google", "Reliable automation, in-depth debugging, and performance analysis in Chrome using Chrome DevTools and Puppeteer.", "https://www.gstatic.com/images/branding/productlogos/chrome/v7/192px.svg"),
        ("flutter", "antigravity-plugins-official", "Dart and Flutter", "Google", "Build with Google", "Official plugin for Dart and Flutter that installs Flutter/Dart Skills, Rules, Custom Agents, and Dart MCP server.", "https://www.gstatic.com/images/branding/productlogos/flutter/v6/192px.svg"),
        ("firebase", "antigravity-plugins-official", "Firebase", "Google", "Build with Google", "Prototype, build & run modern apps that users love with Firebase's backend, AI, and operational infrastructure.", "https://www.gstatic.com/images/branding/productlogos/firebase/v9/192px.svg"),
        ("gemini-api", "antigravity-plugins-official", "Gemini API", "Google", "Build with Google", "Build applications and shell workflows with the Gemini Interactions API, Live API, and Gemini API CLI.", "https://www.gstatic.com/images/branding/productlogos/gemini_2026/v1/web-96dp/logo_gemini_2026_color_2x_web_96dp.png"),
        ("gdocs", "antigravity-plugins-official", "Google Docs", "Google", "Google Workspace", "Read, draft, and edit Google Docs directly from Antigravity.", "https://www.gstatic.com/images/branding/productlogos/docs_2026/v2/web/192px.svg"),
        ("gsheets", "antigravity-plugins-official", "Google Sheets", "Google", "Google Workspace", "Read, write, and format spreadsheets in Google Sheets.", ""),
        ("gslides", "antigravity-plugins-official", "Google Slides", "Google", "Google Workspace", "Read, edit, and export Google Slides presentations.", ""),
        ("gdrive", "antigravity-plugins-official", "Google Drive", "Google", "Google Workspace", "Search, upload, download, and share files in Google Drive.", ""),
        ("gcalendar", "antigravity-plugins-official", "Google Calendar", "Google", "Google Workspace", "Check availability, schedule events, and RSVP on Google Calendar.", ""),
        ("android-cli", "antigravity-plugins-official", "Android CLI", "Google", "Build with Google", "Build, inspect, and debug Android projects and connected devices.", ""),
        ("google-cloud-developer", "antigravity-plugins-official", "Google Cloud Developer", "Google", "Build with Google", "Manage Google Cloud projects, Cloud Run services, and deployment workflows.", ""),
        ("google-maps-platform", "antigravity-plugins-official", "Google Maps Platform", "Google", "Build with Google", "Explore Places, Routes, and Maps Platform APIs and samples.", ""),
        ("google-antigravity-sdk", "antigravity-plugins-official", "Google Antigravity SDK", "Google", "Build with Google", "Skills and references for building agents and plugins on the Antigravity SDK.", ""),
        ("modern-web-guidance", "antigravity-plugins-official", "Modern Web Guidance", "Google", "Build with Google", "Web platform best practices, Core Web Vitals, and modern browser capabilities.", ""),
        ("science-overview", "antigravity-plugins-official", "Science Overview", "Google", "Science", "Antigravity for science highlights, and an overview of the main science plugins.", "https://antigravity.google/assets/image/blog/marketplace-logos/science.svg"),
        ("notion", "antigravity-plugins-partners", "Notion", "Notion", "Featured", "Connect Antigravity to your Notion workspace with the Notion MCP server, plus skills for research and specs.", ""),
        ("linear", "antigravity-plugins-partners", "Linear", "Linear", "Partner Tools", "Search, create, and update Linear issues, cycles, and project roadmaps.", ""),
        ("figma", "antigravity-plugins-partners", "Figma", "Figma", "Partner Tools", "Inspect Figma frames, design tokens, and components with the Figma MCP server.", ""),
        ("stripe", "antigravity-plugins-partners", "Stripe", "Stripe", "Partner Tools", "Interact with Stripe APIs, test webhooks, and manage billing schemas.", ""),
        ("vercel", "antigravity-plugins-partners", "Vercel", "Vercel", "Partner Tools", "Deploy, inspect logs, and manage Vercel projects and previews.", ""),
        ("datadog", "antigravity-plugins-partners", "Datadog", "Datadog", "Partner Tools", "Query Datadog logs, APM traces, metrics, and monitors.", "https://www.gstatic.com/antigravity/plugins-partners/datadog/assets/logo.png?v=7bf6bcac5c85"),
        ("supabase", "antigravity-plugins-partners", "Supabase", "Supabase", "Partner Tools", "Manage Supabase Postgres schemas, edge functions, and auth.", ""),
    ];
    entries
        .into_iter()
        .map(|(id, mp, name, pub_name, shelf, desc, logo)| MarketplacePluginInfo {
            id: id.to_string(),
            marketplace: mp.to_string(),
            install_spec: format!("{id}@{mp}"),
            name: name.to_string(),
            publisher: pub_name.to_string(),
            shelf: shelf.to_string(),
            description: desc.to_string(),
            logo_url: logo.to_string(),
            guide_url: String::new(),
        })
        .collect()
}

pub async fn install_plugin(rootfs: &str, target: &str) -> Result<String> {
    let trimmed = target.trim();
    if trimmed.is_empty() {
        bail!("安装目标不能为空");
    }
    ensure_mounted(rootfs).await?;
    let esc = escape_sh_single(trimmed);
    let cmd = chroot_shell_cmd(rootfs, &format!("agy plugin install '{esc}' </dev/null 2>&1"));
    let (ok, out) = run_su(&cmd).await?;
    if !ok {
        bail!("{}", if out.is_empty() { "agy plugin install 失败".to_string() } else { out });
    }
    Ok(out)
}

pub async fn uninstall_plugin(rootfs: &str, name: &str) -> Result<String> {
    let trimmed = name.trim();
    if trimmed.is_empty() {
        bail!("插件名称不能为空");
    }
    ensure_mounted(rootfs).await?;
    let esc = escape_sh_single(trimmed);
    let cmd = chroot_shell_cmd(rootfs, &format!("agy plugin uninstall '{esc}' </dev/null 2>&1"));
    let (ok, out) = run_su(&cmd).await?;
    if !ok {
        bail!("{}", if out.is_empty() { "agy plugin uninstall 失败".to_string() } else { out });
    }
    Ok(out)
}

pub async fn toggle_plugin(rootfs: &str, dir: &str, enabled: bool) -> Result<String> {
    let trimmed = dir.trim();
    if trimmed.is_empty() {
        bail!("插件目录名不能为空");
    }
    ensure_mounted(rootfs).await?;
    let sub = if enabled { "enable" } else { "disable" };
    let esc = escape_sh_single(trimmed);
    let cmd = chroot_shell_cmd(rootfs, &format!("agy plugin {sub} '{esc}' </dev/null 2>&1"));
    if let Ok((true, out)) = run_su(&cmd).await {
        return Ok(out);
    }

    // Fallback: atomically update /root/.gemini/config/config.json (needed for built-in plugins or custom dirs).
    let py = r#"
import json, os, sys
dname = sys.argv[1]
enabled = sys.argv[2] == "1"
cfg_path = "/root/.gemini/config/config.json"
os.makedirs(os.path.dirname(cfg_path), exist_ok=True)
data = {}
if os.path.isfile(cfg_path):
    try:
        with open(cfg_path, "r", encoding="utf-8") as f:
            data = json.load(f) or {}
    except Exception:
        data = {}
plugins = data.setdefault("plugins", {})
if not isinstance(plugins, dict):
    plugins = {}
    data["plugins"] = plugins
entry = plugins.setdefault(dname, {})
if not isinstance(entry, dict):
    entry = {}
    plugins[dname] = entry
entry["enabled"] = enabled
tmp = cfg_path + ".tmp"
with open(tmp, "w", encoding="utf-8") as f:
    json.dump(data, f, indent=2, ensure_ascii=False)
os.replace(tmp, cfg_path)
print("ok")
"#;
    run_chroot_python(rootfs, py, &[trimmed, if enabled { "1" } else { "0" }]).await
}

pub async fn create_plugin(
    rootfs: &str,
    name: &str,
    display_name: &str,
    description: &str,
) -> Result<String> {
    let safe_name: String = name
        .trim()
        .to_lowercase()
        .chars()
        .map(|c| {
            if c.is_ascii_alphanumeric() || c == '-' || c == '_' {
                c
            } else if c.is_whitespace() {
                '-'
            } else {
                '-'
            }
        })
        .collect::<String>()
        .trim_matches('-')
        .to_string();
    if safe_name.is_empty() {
        bail!("插件名称只能包含字母、数字或连字符");
    }
    let disp = if display_name.trim().is_empty() {
        safe_name.clone()
    } else {
        display_name.trim().to_string()
    };
    let desc = if description.trim().is_empty() {
        format!("Custom plugin {disp}")
    } else {
        description.trim().to_string()
    };

    let py = r###"
import json, os, sys
name, disp, desc = sys.argv[1], sys.argv[2], sys.argv[3]
pdir = os.path.join("/root/.gemini/config/plugins", name)
if os.path.exists(pdir):
    raise RuntimeError(f"Plugin directory already exists: {pdir}")
os.makedirs(os.path.join(pdir, "skills", name), exist_ok=True)
os.makedirs(os.path.join(pdir, "rules"), exist_ok=True)
with open(os.path.join(pdir, "plugin.json"), "w", encoding="utf-8") as f:
    json.dump({
        "name": name,
        "displayName": disp,
        "description": desc,
        "suggestedPrompts": [
            f"Use /{name} to help with the current workspace",
        ]
    }, f, indent=2, ensure_ascii=False)
with open(os.path.join(pdir, "README.md"), "w", encoding="utf-8") as f:
    f.write(f"# {disp}\n\n{desc}\n")
with open(os.path.join(pdir, "skills", name, "SKILL.md"), "w", encoding="utf-8") as f:
    f.write(f"---\nname: {name}\ndescription: {desc}\n---\n\n# {disp}\n\nDescribe instructions for /{name} here.\n")
print(pdir)
"###;
    run_chroot_python(rootfs, py, &[&safe_name, &disp, &desc]).await
}

pub async fn update_plugin_env(
    rootfs: &str,
    plugin_path: &str,
    server_key: &str,
    env_map: &HashMap<String, String>,
) -> Result<String> {
    let trimmed = plugin_path.trim();
    if !(trimmed.starts_with("/root/.gemini/") || trimmed.contains("/.agents/plugins/"))
        || trimmed.contains("..")
    {
        bail!("非法插件路径: {trimmed}");
    }
    let env_json = serde_json::to_string(env_map)?;
    let py = r#"
import json, os, sys
pdir, skey, env_json = sys.argv[1], sys.argv[2], sys.argv[3]
mcp_path = os.path.join(pdir, "mcp_config.json")
if not os.path.isfile(mcp_path):
    raise RuntimeError("mcp_config.json not found")
with open(mcp_path, "r", encoding="utf-8") as f:
    data = json.load(f)
servers = data.get("mcpServers") or data.get("servers") or {}
if skey not in servers:
    raise RuntimeError(f"Server {skey} not found in mcp_config.json")
srv = servers[skey]
env = srv.setdefault("env", {})
updates = json.loads(env_json)
for k, v in updates.items():
    env[str(k)] = str(v)
tmp = mcp_path + ".tmp"
with open(tmp, "w", encoding="utf-8") as f:
    json.dump(data, f, indent=2, ensure_ascii=False)
os.replace(tmp, mcp_path)
print("ok")
"#;
    run_chroot_python(rootfs, py, &[trimmed, server_key, &env_json]).await
}

pub async fn import_plugins(rootfs: &str, source: Option<&str>) -> Result<String> {
    ensure_mounted(rootfs).await?;
    let inner = match source.map(str::trim).filter(|s| !s.is_empty()) {
        Some(src) => format!("agy plugin import '{}' </dev/null 2>&1", escape_sh_single(src)),
        None => "agy plugin import </dev/null 2>&1".to_string(),
    };
    let cmd = chroot_shell_cmd(rootfs, &inner);
    let (ok, out) = run_su(&cmd).await?;
    if !ok {
        bail!("{}", if out.is_empty() { "agy plugin import 失败".to_string() } else { out });
    }
    Ok(out)
}

pub async fn mcp_add(
    rootfs: &str,
    name: &str,
    command: &str,
    args: &[String],
    url: &str,
    env: &HashMap<String, String>,
) -> Result<String> {
    let trimmed = name.trim();
    if trimmed.is_empty() {
        bail!("MCP 服务器名称不能为空");
    }
    let payload = json!({
        "name": trimmed,
        "command": command.trim(),
        "args": args,
        "url": url.trim(),
        "env": env,
    })
    .to_string();
    let py = r#"
import json, os, sys
cfg = json.loads(sys.argv[1])
path = "/root/.gemini/config/mcp_config.json"
os.makedirs(os.path.dirname(path), exist_ok=True)
data = {}
if os.path.isfile(path):
    try:
        with open(path, "r", encoding="utf-8") as f:
            raw = f.read().strip()
            if raw:
                data = json.loads(raw)
    except Exception:
        data = {}
servers = data.setdefault("mcpServers", {})
entry = {}
if cfg.get("url"):
    entry["serverUrl"] = cfg["url"]
else:
    entry["command"] = cfg["command"]
    if cfg.get("args"):
        entry["args"] = cfg["args"]
if cfg.get("env"):
    entry["env"] = cfg["env"]
servers[cfg["name"]] = entry
tmp = path + ".tmp"
with open(tmp, "w", encoding="utf-8") as f:
    json.dump(data, f, indent=2, ensure_ascii=False)
os.replace(tmp, path)
print("ok")
"#;
    run_chroot_python(rootfs, py, &[&payload]).await
}

pub async fn mcp_remove(rootfs: &str, name: &str) -> Result<String> {
    ensure_mounted(rootfs).await?;
    let esc = escape_sh_single(name.trim());
    let cmd = chroot_shell_cmd(rootfs, &format!("agy mcp remove '{esc}' </dev/null 2>&1"));
    if let Ok((true, out)) = run_su(&cmd).await {
        return Ok(out);
    }
    let py = r#"
import json, os, sys
name = sys.argv[1]
path = "/root/.gemini/config/mcp_config.json"
if not os.path.isfile(path):
    print("ok"); sys.exit(0)
with open(path, "r", encoding="utf-8") as f:
    data = json.load(f) or {}
servers = data.get("mcpServers") or {}
servers.pop(name, None)
tmp = path + ".tmp"
with open(tmp, "w", encoding="utf-8") as f:
    json.dump(data, f, indent=2, ensure_ascii=False)
os.replace(tmp, path)
print("ok")
"#;
    run_chroot_python(rootfs, py, &[name.trim()]).await
}

pub async fn mcp_toggle(rootfs: &str, name: &str, enabled: bool) -> Result<String> {
    ensure_mounted(rootfs).await?;
    let sub = if enabled { "enable" } else { "disable" };
    let esc = escape_sh_single(name.trim());
    let cmd = chroot_shell_cmd(rootfs, &format!("agy mcp {sub} '{esc}' </dev/null 2>&1"));
    if let Ok((true, out)) = run_su(&cmd).await {
        return Ok(out);
    }
    let py = r#"
import json, os, sys
name, disabled = sys.argv[1], sys.argv[2] == "1"
path = "/root/.gemini/config/mcp_config.json"
if not os.path.isfile(path):
    raise RuntimeError("mcp_config.json not found")
with open(path, "r", encoding="utf-8") as f:
    data = json.load(f) or {}
servers = data.get("mcpServers") or {}
if name not in servers:
    raise RuntimeError(f"MCP server {name} not found")
servers[name]["disabled"] = disabled
tmp = path + ".tmp"
with open(tmp, "w", encoding="utf-8") as f:
    json.dump(data, f, indent=2, ensure_ascii=False)
os.replace(tmp, path)
print("ok")
"#;
    run_chroot_python(rootfs, py, &[name.trim(), if enabled { "0" } else { "1" }]).await
}

// --- Sidecar Web UI Manager ---

struct RunningSidecar {
    port: u16,
    child: Child,
}

#[derive(Clone, Default)]
pub struct SidecarManager {
    inner: Arc<Mutex<HashMap<String, RunningSidecar>>>,
}

impl SidecarManager {
    pub async fn start_sidecar(
        &self,
        rootfs: &str,
        sidecar_id: &str,
        sidecar_dir: &str,
        view_path: &str,
        session_id: Option<&str>,
    ) -> Result<String> {
        ensure_mounted(rootfs).await?;
        let dir_clean = sidecar_dir.trim();
        if dir_clean.is_empty() || dir_clean.contains("..") {
            bail!("非法 Sidecar 目录");
        }

        let norm_view = if view_path.trim().is_empty() {
            "/".to_string()
        } else if view_path.starts_with('/') {
            view_path.to_string()
        } else {
            format!("/{view_path}")
        };

        // Check existing running instance
        {
            let mut guard = self.inner.lock().await;
            if let Some(existing) = guard.get_mut(sidecar_id) {
                let alive = existing.child.try_wait().ok().flatten().is_none()
                    && TcpStream::connect(("127.0.0.1", existing.port)).await.is_ok();
                if alive {
                    return Ok(format!("http://127.0.0.1:{}{norm_view}", existing.port));
                }
                let _ = existing.child.kill().await;
                guard.remove(sidecar_id);
            }
        }

        // Read sidecar.json inside chroot
        let sj_cmd = chroot_shell_cmd(
            rootfs,
            &format!("cat '{}/sidecar.json' 2>/dev/null", escape_sh_single(dir_clean)),
        );
        let (ok, sj_raw) = run_su(&sj_cmd).await?;
        if !ok || sj_raw.trim().is_empty() {
            bail!("无法读取 {dir_clean}/sidecar.json");
        }
        let sj: Value = serde_json::from_str(&sj_raw).context("解析 sidecar.json 失败")?;
        let command = sj
            .get("command")
            .and_then(|v| v.as_str())
            .unwrap_or("node")
            .trim()
            .to_string();
        let args: Vec<String> = sj
            .get("args")
            .and_then(|v| v.as_array())
            .map(|a| {
                a.iter()
                    .filter_map(|x| x.as_str().map(String::from))
                    .collect()
            })
            .unwrap_or_default();

        // Check binary exists inside chroot
        let bin_check = chroot_shell_cmd(
            rootfs,
            &format!("command -v '{}' >/dev/null 2>&1", escape_sh_single(&command)),
        );
        let (bin_ok, _) = run_su(&bin_check).await?;
        if !bin_ok {
            if command == "node" {
                bail!("Node.js 未安装在 Chroot 中（Sidecar 需要 node 运行时，可点击「一键安装 Node.js」或运行 apt install -y nodejs）");
            }
            bail!("Sidecar 运行时 '{command}' 未安装在 Chroot 中");
        }

        let listener = TcpListener::bind("127.0.0.1:0").context("无法分配本地端口")?;
        let port = listener.local_addr()?.port();
        drop(listener);

        let mut env_prefix = format!(
            "PORT={port} SIDECAR_PORT={port} ANTIGRAVITY_SIDECAR_PORT={port} ANTIGRAVITY_APP_DATA_DIR=/root/.gemini/antigravity-cli"
        );
        if let Some(sid) = session_id.filter(|s| !s.is_empty()) {
            env_prefix.push_str(&format!(
                " ANTIGRAVITY_CONVERSATION_ID='{}'",
                escape_sh_single(sid)
            ));
        }
        if let Some(env_obj) = sj.get("env").and_then(|v| v.as_object()) {
            for (k, v) in env_obj {
                if let Some(vs) = v.as_str() {
                    if !vs.starts_with("${flag:") {
                        env_prefix.push_str(&format!(
                            " {}='{}'",
                            escape_sh_single(k),
                            escape_sh_single(vs)
                        ));
                    }
                }
            }
        }

        let mut arg_str = String::new();
        for a in &args {
            arg_str.push_str(" '");
            arg_str.push_str(&escape_sh_single(a));
            arg_str.push('\'');
        }
        let inner_run = format!(
            "cd '{}' && {env_prefix} '{}' {arg_str}",
            escape_sh_single(dir_clean),
            escape_sh_single(&command)
        );
        let wrapped = chroot_shell_cmd(rootfs, &inner_run);

        let child = Command::new("su")
            .args(["-M", "-c", &wrapped])
            .stdin(Stdio::null())
            .stdout(Stdio::null())
            .stderr(Stdio::piped())
            .kill_on_drop(true)
            .spawn()
            .context("启动 Sidecar 进程失败")?;

        // Poll until TCP port accepts connections (up to 3.5s)
        let mut ready = false;
        for _ in 0..35 {
            if TcpStream::connect(("127.0.0.1", port)).await.is_ok() {
                ready = true;
                break;
            }
            tokio::time::sleep(Duration::from_millis(100)).await;
        }
        if !ready {
            warn!("sidecar {sidecar_id} started on :{port} but TCP probe timed out");
        } else {
            info!("sidecar {sidecar_id} ready on http://127.0.0.1:{port}{norm_view}");
        }

        let mut guard = self.inner.lock().await;
        guard.insert(
            sidecar_id.to_string(),
            RunningSidecar { port, child },
        );

        Ok(format!("http://127.0.0.1:{port}{norm_view}"))
    }
}
