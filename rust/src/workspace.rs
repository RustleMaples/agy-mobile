use crate::chroot::{chroot_shell_cmd, ensure_mounted};
use crate::mcp_apps::write_chroot_file_bytes;
use crate::plugins::{decode_base64, escape_sh_single, run_chroot_python};
use crate::types::{ArtifactInfo, GitReviewSummary, ProjectInfo, WorkspaceFileEntry};
use anyhow::{anyhow, bail, Context, Result};
use serde_json::{json, Value};
use std::process::Stdio;
use std::time::Duration;
use tokio::process::Command;

pub fn strip_ansi(input: &str) -> String {
    let mut out = String::with_capacity(input.len());
    let mut chars = input.chars().peekable();
    while let Some(c) = chars.next() {
        if c == '\x1b' {
            if matches!(chars.peek(), Some('[')) {
                chars.next();
                for nc in chars.by_ref() {
                    if nc.is_ascii_alphabetic() {
                        break;
                    }
                }
            }
        } else {
            out.push(c);
        }
    }
    out
}

const LIST_FILES_PY: &str = r#"
import json, os, sys

base_dir = sys.argv[1] if len(sys.argv) > 1 and sys.argv[1].strip() else "/sdcard"
query = (sys.argv[2] if len(sys.argv) > 2 else "").strip().lower()
skip_dirs = {".git", "node_modules", "target", ".dart_tool", "build", "__pycache__"}

if not os.path.isdir(base_dir):
    print("[]")
    sys.exit(0)

out = []
if not query:
    try:
        entries = os.listdir(base_dir)
    except Exception:
        entries = []
    dirs = []
    files = []
    for name in entries:
        full = os.path.join(base_dir, name)
        try:
            is_dir = os.path.isdir(full)
            sz = 0 if is_dir else os.path.getsize(full)
        except Exception:
            is_dir = False
            sz = 0
        ext = "" if is_dir else os.path.splitext(name)[1].lower()
        item = {"name": name, "path": full, "is_dir": is_dir, "size": sz, "ext": ext}
        if is_dir:
            dirs.append(item)
        else:
            files.append(item)
    dirs.sort(key=lambda x: x["name"].lower())
    files.sort(key=lambda x: x["name"].lower())
    out = (dirs + files)[:300]
else:
    for root, dnames, fnames in os.walk(base_dir):
        dnames[:] = [d for d in dnames if d not in skip_dirs]
        for name in sorted(dnames):
            full = os.path.join(root, name)
            rel = os.path.relpath(full, base_dir)
            if query in rel.lower():
                out.append({"name": rel, "path": full, "is_dir": True, "size": 0, "ext": ""})
                if len(out) >= 60:
                    break
        if len(out) >= 60:
            break
        for name in sorted(fnames):
            full = os.path.join(root, name)
            rel = os.path.relpath(full, base_dir)
            if query in rel.lower():
                try:
                    sz = os.path.getsize(full)
                except Exception:
                    sz = 0
                out.append({
                    "name": rel,
                    "path": full,
                    "is_dir": False,
                    "size": sz,
                    "ext": os.path.splitext(name)[1].lower(),
                })
                if len(out) >= 60:
                    break
        if len(out) >= 60:
            break

print(json.dumps(out, ensure_ascii=False))
"#;

pub async fn list_files(
    rootfs: &str,
    dir: &str,
    query: &str,
) -> Result<Vec<WorkspaceFileEntry>> {
    let raw = run_chroot_python(rootfs, LIST_FILES_PY, &[dir, query]).await?;
    let start = raw.find('[').unwrap_or(0);
    let list: Vec<WorkspaceFileEntry> =
        serde_json::from_str(&raw[start..]).context("parse WorkspaceFileEntry list")?;
    Ok(list)
}

const READ_FILE_PY: &str = r#"
import json, os, sys

path = sys.argv[1]
if not os.path.isfile(path):
    raise RuntimeError(f"File not found: {path}")

max_bytes = 512 * 1024
sz = os.path.getsize(path)
with open(path, "rb") as f:
    chunk = f.read(max_bytes)

is_bin = b"\x00" in chunk
if not is_bin:
    try:
        text = chunk.decode("utf-8")
    except UnicodeDecodeError:
        text = chunk.decode("utf-8", errors="replace")
        bad = text.count("\ufffd")
        if len(text) > 0 and bad / len(text) > 0.15:
            is_bin = True
else:
    text = ""

print(json.dumps({
    "path": path,
    "content": "" if is_bin else text,
    "truncated": sz > max_bytes,
    "is_binary": is_bin,
    "size": sz,
}, ensure_ascii=False))
"#;

pub async fn read_file(rootfs: &str, path: &str) -> Result<Value> {
    if path.trim().is_empty() {
        bail!("文件路径不能为空");
    }
    let raw = run_chroot_python(rootfs, READ_FILE_PY, &[path.trim()]).await?;
    let start = raw.find('{').unwrap_or(0);
    let v: Value = serde_json::from_str(&raw[start..]).context("parse read_file JSON")?;
    Ok(v)
}

pub async fn write_file(
    rootfs: &str,
    path: &str,
    content: &str,
    is_base64: bool,
) -> Result<()> {
    let trimmed = path.trim();
    if trimmed.is_empty() {
        bail!("文件路径不能为空");
    }
    let bytes = if is_base64 {
        decode_base64(content).ok_or_else(|| anyhow!("invalid base64 content"))?
    } else {
        content.as_bytes().to_vec()
    };
    write_chroot_file_bytes(rootfs, trimmed, &bytes).await
}

const GIT_REVIEW_PY: &str = r#"
import json, os, subprocess, sys

ws = sys.argv[1] if len(sys.argv) > 1 and sys.argv[1].strip() else "/sdcard"
if not os.path.isdir(ws):
    print(json.dumps({"is_git_repo": False, "branch": "", "total_added": 0, "total_deleted": 0, "files": []}))
    sys.exit(0)

def git(*args):
    return subprocess.run(
        ["git", "-C", ws, *args],
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
        timeout=10,
    )

chk = git("rev-parse", "--is-inside-work-tree")
if chk.returncode != 0 or chk.stdout.strip() != "true":
    print(json.dumps({"is_git_repo": False, "branch": "", "total_added": 0, "total_deleted": 0, "files": []}))
    sys.exit(0)

br_res = git("rev-parse", "--abbrev-ref", "HEAD")
branch = br_res.stdout.strip() if br_res.returncode == 0 else ""

st_res = git("status", "--porcelain")
status_map = {}
ordered_paths = []
for line in st_res.stdout.splitlines():
    if len(line) < 4:
        continue
    code = line[:2]
    p = line[3:].strip()
    if " -> " in p:
        p = p.split(" -> ", 1)[1].strip()
    p = p.strip('"')
    st_label = "modified"
    if "?" in code or "A" in code:
        st_label = "added" if "A" in code else "untracked"
    elif "D" in code:
        st_label = "deleted"
    elif "R" in code:
        st_label = "renamed"
    status_map[p] = st_label
    if p not in ordered_paths:
        ordered_paths.append(p)

num_res = git("diff", "HEAD", "--numstat")
if num_res.returncode != 0:
    num_res = git("diff", "--numstat")
stats_map = {}
for line in num_res.stdout.splitlines():
    parts = line.split("\t")
    if len(parts) >= 3:
        try:
            a = int(parts[0]) if parts[0] != "-" else 0
            d = int(parts[1]) if parts[1] != "-" else 0
        except ValueError:
            a, d = 0, 0
        stats_map[parts[2]] = (a, d)

files_out = []
total_a = 0
total_d = 0
for p in ordered_paths[:40]:
    st_label = status_map.get(p, "modified")
    a, d = stats_map.get(p, (0, 0))
    diff_txt = ""
    if st_label == "untracked":
        full = os.path.join(ws, p)
        if os.path.isfile(full):
            try:
                with open(full, "r", encoding="utf-8", errors="replace") as f:
                    lines = [f.readline() for _ in range(100)]
                lines = [ln.rstrip("\n") for ln in lines if ln != ""]
                a = len(lines)
                diff_txt = "\n".join([f"+++ b/{p}", f"@@ -0,0 +1,{len(lines)} @@"] + ["+" + ln for ln in lines])
            except Exception:
                diff_txt = ""
    else:
        df = git("diff", "HEAD", "--", p)
        if df.returncode != 0:
            df = git("diff", "--", p)
        diff_txt = df.stdout or ""
    if len(diff_txt) > 81920:
        diff_txt = diff_txt[:81920] + "\n... [diff truncated]"
    total_a += a
    total_d += d
    files_out.append({
        "path": p,
        "status": st_label,
        "added": a,
        "deleted": d,
        "diff": diff_txt,
    })

print(json.dumps({
    "is_git_repo": True,
    "branch": branch,
    "total_added": total_a,
    "total_deleted": total_d,
    "files": files_out,
}, ensure_ascii=False))
"#;

pub async fn git_review(rootfs: &str, workspace: &str) -> Result<GitReviewSummary> {
    let raw = run_chroot_python(rootfs, GIT_REVIEW_PY, &[workspace]).await?;
    let start = raw.find('{').unwrap_or(0);
    let summary: GitReviewSummary =
        serde_json::from_str(&raw[start..]).context("parse GitReviewSummary")?;
    Ok(summary)
}

const LIST_ARTIFACTS_PY: &str = r###"
import datetime, json, os, sys

sid = sys.argv[1] if len(sys.argv) > 1 else ""
if not sid:
    print("[]")
    sys.exit(0)

base = os.path.join("/root/.gemini/antigravity-cli/brain", sid)
if not os.path.isdir(base):
    print("[]")
    sys.exit(0)

items = []
for name in sorted(os.listdir(base)):
    full = os.path.join(base, name)
    if not os.path.isfile(full) or not name.lower().endswith(".md"):
        continue
    try:
        st = os.stat(full)
        with open(full, "r", encoding="utf-8", errors="replace") as f:
            txt = f.read(8192)
        title = os.path.splitext(name)[0].replace("_", " ").replace("-", " ").title()
        summary = ""
        for raw_ln in txt.splitlines():
            ln = raw_ln.strip()
            if not ln:
                continue
            if ln.startswith("# ") and not summary:
                title = ln[2:].strip()
                continue
            if not ln.startswith("#") and not ln.startswith("```") and not ln.startswith("---"):
                summary = ln[:180]
                break
        dt = datetime.datetime.fromtimestamp(st.st_mtime, datetime.timezone.utc).isoformat()
        items.append({
            "id": name,
            "title": title,
            "filename": name,
            "path": full,
            "summary": summary,
            "size": st.st_size,
            "updated_at": dt,
        })
    except Exception:
        pass

items.sort(key=lambda x: x["updated_at"], reverse=True)
print(json.dumps(items, ensure_ascii=False))
"###;

pub async fn list_artifacts(rootfs: &str, session_id: &str) -> Result<Vec<ArtifactInfo>> {
    if session_id.trim().is_empty()
        || !session_id
            .chars()
            .all(|c| c.is_ascii_alphanumeric() || c == '-' || c == '_')
    {
        return Ok(Vec::new());
    }
    let raw = run_chroot_python(rootfs, LIST_ARTIFACTS_PY, &[session_id.trim()]).await?;
    let start = raw.find('[').unwrap_or(0);
    let list: Vec<ArtifactInfo> =
        serde_json::from_str(&raw[start..]).context("parse ArtifactInfo list")?;
    Ok(list)
}

const LIST_PROJECTS_PY: &str = r#"
import json, os, sys

active_ws = sys.argv[1] if len(sys.argv) > 1 else "/sdcard"
projects = []
seen = set()

def add_proj(pid, name, path):
    p = os.path.normpath(path) if path else ""
    if not p or p in seen:
        return
    seen.add(p)
    projects.append({"id": pid, "name": name, "path": p})

pdir = "/root/.gemini/config/projects"
if os.path.isdir(pdir):
    for fn in sorted(os.listdir(pdir)):
        if not fn.endswith(".json"):
            continue
        full = os.path.join(pdir, fn)
        try:
            with open(full, "r", encoding="utf-8") as f:
                data = json.load(f) or {}
            pid = str(data.get("id") or os.path.splitext(fn)[0])
            name = str(data.get("name") or pid)
            ws = data.get("workspace") or data.get("path") or ""
            if isinstance(ws, str) and ws.strip() and os.path.isdir(ws.strip()):
                add_proj(pid, name, ws.strip())
        except Exception:
            pass

for cand in [active_ws, "/workspace/agy-mobile", "/workspace", "/sdcard", "/root"]:
    if cand and os.path.isdir(cand):
        base = os.path.basename(cand.rstrip("/")) or "/"
        add_proj(base, base, cand)

if os.path.isdir("/workspace"):
    try:
        for ch in sorted(os.listdir("/workspace")):
            full = os.path.join("/workspace", ch)
            if os.path.isdir(full) and not ch.startswith("."):
                add_proj(ch, ch, full)
    except Exception:
        pass

print(json.dumps(projects, ensure_ascii=False))
"#;

pub async fn list_projects(rootfs: &str, active_workspace: &str) -> Result<Vec<ProjectInfo>> {
    let raw = run_chroot_python(rootfs, LIST_PROJECTS_PY, &[active_workspace]).await?;
    let start = raw.find('[').unwrap_or(0);
    let list: Vec<ProjectInfo> =
        serde_json::from_str(&raw[start..]).context("parse ProjectInfo list")?;
    Ok(list)
}

pub async fn run_terminal(rootfs: &str, cwd: &str, cmd_str: &str) -> Result<Value> {
    let trimmed = cmd_str.trim();
    if trimmed.is_empty() {
        bail!("终端命令不能为空");
    }
    ensure_mounted(rootfs).await?;
    let dir = if cwd.trim().is_empty() {
        "/sdcard"
    } else {
        cwd.trim()
    };
    let inner = format!(
        "cd '{}' 2>/dev/null || cd /; {}",
        escape_sh_single(dir),
        trimmed
    );
    let wrapped = chroot_shell_cmd(rootfs, &inner);

    let fut = Command::new("su")
        .args(["-M", "-c", &wrapped])
        .stdin(Stdio::null())
        .stdout(Stdio::piped())
        .stderr(Stdio::piped())
        .kill_on_drop(true)
        .output();

    let output = match tokio::time::timeout(Duration::from_secs(30), fut).await {
        Ok(res) => res.context("failed to spawn terminal command")?,
        Err(_) => {
            return Ok(json!({
                "ok": false,
                "exit_code": 124,
                "output": "命令执行超时（30s）",
            }));
        }
    };

    let mut text = String::from_utf8_lossy(&output.stdout).to_string();
    let stderr = String::from_utf8_lossy(&output.stderr);
    if !stderr.is_empty() {
        if !text.is_empty() && !text.ends_with('\n') {
            text.push('\n');
        }
        text.push_str(&stderr);
    }
    let clean = strip_ansi(&text);
    let capped = if clean.len() > 262_144 {
        let mut end = 262_144;
        while !clean.is_char_boundary(end) {
            end -= 1;
        }
        format!("{}\n… [output truncated]", &clean[..end])
    } else {
        clean
    };

    Ok(json!({
        "ok": output.status.success(),
        "exit_code": output.status.code().unwrap_or(-1),
        "output": capped,
    }))
}
