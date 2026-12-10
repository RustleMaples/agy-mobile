use crate::chroot::{chroot_shell_cmd, ensure_mounted, run_su};
use crate::plugins::{decode_base64, encode_base64, escape_sh_single, run_chroot_python};
use crate::types::{McpAppEntrypointInfo, McpAppToolInfo};
use anyhow::{anyhow, bail, Context, Result};
use serde::Deserialize;
use serde_json::{json, Value};
use std::collections::HashMap;
use std::process::Stdio;
use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::Arc;
use std::time::{Duration, SystemTime, UNIX_EPOCH};
use tokio::io::{AsyncBufReadExt, AsyncWriteExt, BufReader};
use tokio::process::{Child, ChildStdin, Command};
use tokio::sync::{oneshot, Mutex};
use tracing::warn;

#[derive(Debug, Clone, Deserialize)]
struct McpServerConfig {
    server_key: String,
    plugin_dir: String,
    #[allow(dead_code)]
    plugin_root: String,
    command: String,
    #[serde(default)]
    args: Vec<String>,
    #[serde(default)]
    env: HashMap<String, String>,
    #[serde(default)]
    url: String,
    #[serde(default)]
    headers: HashMap<String, String>,
}

const COLLECT_MCP_CONFIGS_PY: &str = r#"
import json, os, re, sys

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
            if esc: esc = False
            elif ch == "\\": esc = True
            elif ch == '"': in_str = False
            i += 1
        else:
            if ch == '"':
                in_str = True
                out.append(ch)
                i += 1
            elif ch == "/" and i + 1 < n and text[i + 1] == "/":
                i += 2
                while i < n and text[i] != "\n": i += 1
            elif ch == "/" and i + 1 < n and text[i + 1] == "*":
                i += 2
                while i + 1 < n and not (text[i] == "*" and text[i + 1] == "/"): i += 1
                i += 2
            else:
                out.append(ch)
                i += 1
    cleaned = "".join(out)
    res = []
    in_str = False
    esc = False
    j = 0
    m = len(cleaned)
    while j < m:
        ch = cleaned[j]
        if in_str:
            res.append(ch)
            if esc: esc = False
            elif ch == "\\": esc = True
            elif ch == '"': in_str = False
            j += 1
        else:
            if ch == '"':
                in_str = True
                res.append(ch)
                j += 1
            elif ch == ",":
                k = j + 1
                while k < m and cleaned[k] in " \t\r\n": k += 1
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

def expand_vars(val, p_root, p_data):
    if not isinstance(val, str):
        return str(val)
    return val.replace("${PLUGIN_ROOT}", p_root).replace("${PLUGIN_DATA}", p_data)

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

cfg = read_json("/root/.gemini/config/config.json", {}) or {}
p_state = cfg.get("plugins") or {}
if not isinstance(p_state, dict):
    p_state = {}

roots = [
    "/root/.gemini/antigravity-cli/builtin/plugins",
    "/root/.gemini/config/plugins",
    os.path.join(workspace, ".agents", "plugins"),
]

configs = []
seen = set()

def collect_mcp_file(mcp_path, plugin_dir_name, plugin_root):
    data = read_json(mcp_path, {})
    if not isinstance(data, dict):
        return
    servers = data.get("mcpServers") or data.get("servers") or {}
    if not isinstance(servers, dict):
        return
    p_data = os.path.join("/root/.gemini/config/plugin_data", plugin_dir_name or "standalone")
    for key, srv in servers.items():
        if not isinstance(srv, dict):
            continue
        if bool(srv.get("disabled", False)):
            continue
        env_raw = srv.get("env") or {}
        env = {}
        missing = False
        if isinstance(env_raw, dict):
            for ek, ev in env_raw.items():
                s = "" if ev is None else str(ev)
                if s.strip() == "" or re.match(r"^\$\{[A-Za-z0-9_]+\}$", s.strip()):
                    missing = True
                else:
                    env[str(ek)] = expand_vars(s, plugin_root, p_data)
        if missing:
            continue
        cmd = expand_vars(srv.get("command") or "", plugin_root, p_data)
        args = [expand_vars(a, plugin_root, p_data) for a in (srv.get("args") or []) if a is not None]
        url = expand_vars(srv.get("serverUrl") or srv.get("url") or srv.get("httpUrl") or "", plugin_root, p_data)
        headers_raw = srv.get("headers") or {}
        headers = {}
        if isinstance(headers_raw, dict):
            for hk, hv in headers_raw.items():
                headers[str(hk)] = expand_vars(hv, plugin_root, p_data)
        skey = f"{plugin_dir_name}_{key}" if plugin_dir_name else str(key)
        configs.append({
            "server_key": skey,
            "plugin_dir": plugin_dir_name or "",
            "plugin_root": plugin_root,
            "command": cmd,
            "args": args,
            "env": env,
            "url": url,
            "headers": headers,
        })

for root_dir in roots:
    if not os.path.isdir(root_dir):
        continue
    for ch in sorted(os.listdir(root_dir)):
        pdir = os.path.join(root_dir, ch)
        if not os.path.isdir(pdir):
            continue
        real = os.path.realpath(pdir)
        if real in seen:
            continue
        seen.add(real)
        manifest = read_plugin_manifest(pdir)
        if manifest is None:
            continue
        name = str(manifest.get("name") or ch)
        disabled_def = bool(manifest.get("disabled", False))
        st = p_state.get(ch) or p_state.get(name)
        enabled = bool(st["enabled"]) if isinstance(st, dict) and "enabled" in st else (not disabled_def)
        if not enabled:
            continue
        mcp_file = os.path.join(pdir, "mcp_config.json")
        if os.path.isfile(mcp_file):
            collect_mcp_file(mcp_file, ch, pdir)

standalone_mcp = "/root/.gemini/config/mcp_config.json"
if os.path.isfile(standalone_mcp):
    collect_mcp_file(standalone_mcp, "", "/root/.gemini/config")

print(json.dumps(configs, ensure_ascii=False))
"#;

pub struct McpStdioClient {
    child: Mutex<Child>,
    stdin: Mutex<ChildStdin>,
    next_id: AtomicU64,
    pending: Arc<Mutex<HashMap<u64, oneshot::Sender<Result<Value>>>>>,
}

impl McpStdioClient {
    async fn start(rootfs: &str, cfg: &McpServerConfig) -> Result<Arc<Self>> {
        ensure_mounted(rootfs).await?;
        let mut inner = String::new();
        if !cfg.plugin_root.is_empty() {
            inner.push_str(&format!(
                "mkdir -p '/root/.gemini/config/plugin_data/{}' && cd '{}' && ",
                escape_sh_single(&cfg.plugin_dir),
                escape_sh_single(&cfg.plugin_root),
            ));
        }
        for (k, v) in &cfg.env {
            inner.push_str(&format!(
                "{}='{}' ",
                escape_sh_single(k),
                escape_sh_single(v)
            ));
        }
        inner.push_str(&format!("'{}'", escape_sh_single(&cfg.command)));
        for a in &cfg.args {
            inner.push_str(&format!(" '{}'", escape_sh_single(a)));
        }

        let wrapped = chroot_shell_cmd(rootfs, &inner);
        let mut child = Command::new("su")
            .args(["-M", "-c", &wrapped])
            .stdin(Stdio::piped())
            .stdout(Stdio::piped())
            .stderr(Stdio::piped())
            .kill_on_drop(true)
            .spawn()
            .with_context(|| format!("failed to spawn MCP server {}", cfg.server_key))?;

        let stdin = child.stdin.take().context("missing MCP stdin")?;
        let stdout = child.stdout.take().context("missing MCP stdout")?;
        let stderr = child.stderr.take();

        let pending: Arc<Mutex<HashMap<u64, oneshot::Sender<Result<Value>>>>> =
            Arc::new(Mutex::new(HashMap::new()));

        if let Some(err) = stderr {
            let skey = cfg.server_key.clone();
            tokio::spawn(async move {
                let mut lines = BufReader::new(err).lines();
                while let Ok(Some(line)) = lines.next_line().await {
                    warn!("[mcp:{skey}] {line}");
                }
            });
        }

        let pending_reader = Arc::clone(&pending);
        tokio::spawn(async move {
            let mut lines = BufReader::new(stdout).lines();
            while let Ok(Some(line)) = lines.next_line().await {
                let trimmed = line.trim();
                if trimmed.is_empty() || !trimmed.starts_with('{') {
                    continue;
                }
                let Ok(msg) = serde_json::from_str::<Value>(trimmed) else {
                    continue;
                };
                if msg.get("method").is_none() && msg.get("id").is_some() {
                    if let Some(id) = msg.get("id").and_then(|v| v.as_u64()) {
                        if let Some(ch) = pending_reader.lock().await.remove(&id) {
                            if let Some(err) = msg.get("error") {
                                let _ = ch.send(Err(anyhow!("MCP error: {err}")));
                            } else {
                                let _ = ch.send(Ok(
                                    msg.get("result").cloned().unwrap_or(Value::Null),
                                ));
                            }
                        }
                    }
                }
            }
            for (_, ch) in pending_reader.lock().await.drain() {
                let _ = ch.send(Err(anyhow!("MCP server process exited")));
            }
        });

        let client = Arc::new(Self {
            child: Mutex::new(child),
            stdin: Mutex::new(stdin),
            next_id: AtomicU64::new(1),
            pending,
        });

        let _ = client
            .request(
                "initialize",
                json!({
                    "protocolVersion": "2024-11-05",
                    "capabilities": {
                        "extensions": {
                            "io.modelcontextprotocol/ui": {
                                "mimeTypes": ["text/html;profile=mcp-app"]
                            },
                            "com.google.antigravity/ui": {
                                "entrypoints": ["aux_pane", "global", "file"]
                            }
                        }
                    },
                    "clientInfo": { "name": "Antigravity", "version": "4.0.0" }
                }),
                Duration::from_secs(5),
            )
            .await?;

        let _ = client.notify("notifications/initialized", json!({})).await;
        Ok(client)
    }

    async fn is_alive(&self) -> bool {
        let mut guard = self.child.lock().await;
        matches!(guard.try_wait(), Ok(None))
    }

    async fn kill(&self) {
        let mut guard = self.child.lock().await;
        let _ = guard.kill().await;
    }

    async fn request(&self, method: &str, params: Value, dur: Duration) -> Result<Value> {
        let id = self.next_id.fetch_add(1, Ordering::SeqCst);
        let (tx, rx) = oneshot::channel();
        self.pending.lock().await.insert(id, tx);

        let payload = json!({
            "jsonrpc": "2.0",
            "id": id,
            "method": method,
            "params": params,
        });
        if let Err(e) = self.write_json(&payload).await {
            self.pending.lock().await.remove(&id);
            return Err(e);
        }

        match tokio::time::timeout(dur, rx).await {
            Ok(Ok(res)) => res,
            Ok(Err(_)) => Err(anyhow!("MCP response channel closed")),
            Err(_) => {
                self.pending.lock().await.remove(&id);
                Err(anyhow!("MCP request '{method}' timed out"))
            }
        }
    }

    async fn notify(&self, method: &str, params: Value) -> Result<()> {
        let payload = json!({
            "jsonrpc": "2.0",
            "method": method,
            "params": params,
        });
        self.write_json(&payload).await
    }

    async fn write_json(&self, val: &Value) -> Result<()> {
        let mut line = serde_json::to_string(val)?;
        line.push('\n');
        let mut stdin = self.stdin.lock().await;
        stdin.write_all(line.as_bytes()).await?;
        stdin.flush().await?;
        Ok(())
    }
}

#[derive(Clone, Default)]
pub struct McpAppHost {
    clients: Arc<Mutex<HashMap<String, Arc<McpStdioClient>>>>,
    configs: Arc<Mutex<HashMap<String, McpServerConfig>>>,
    http_sessions: Arc<Mutex<HashMap<String, String>>>,
    opaque_files: Arc<Mutex<HashMap<String, String>>>,
    opaque_counter: Arc<AtomicU64>,
}

impl McpAppHost {
    async fn refresh_configs(&self, rootfs: &str, workspace: &str) -> Result<Vec<McpServerConfig>> {
        let raw = run_chroot_python(rootfs, COLLECT_MCP_CONFIGS_PY, &[workspace]).await?;
        let start = raw.find('[').unwrap_or(0);
        let list: Vec<McpServerConfig> =
            serde_json::from_str(&raw[start..]).context("parse MCP server configs")?;
        let mut map = self.configs.lock().await;
        map.clear();
        for cfg in &list {
            map.insert(cfg.server_key.clone(), cfg.clone());
        }
        Ok(list)
    }

    async fn get_or_connect_stdio(
        &self,
        rootfs: &str,
        cfg: &McpServerConfig,
    ) -> Result<Arc<McpStdioClient>> {
        {
            let mut guard = self.clients.lock().await;
            if let Some(c) = guard.get(&cfg.server_key) {
                if c.is_alive().await {
                    return Ok(Arc::clone(c));
                }
                guard.remove(&cfg.server_key);
            }
        }
        let client = McpStdioClient::start(rootfs, cfg).await?;
        self.clients
            .lock()
            .await
            .insert(cfg.server_key.clone(), Arc::clone(&client));
        Ok(client)
    }

    async fn http_rpc(
        &self,
        rootfs: &str,
        cfg: &McpServerConfig,
        method: &str,
        params: Value,
        dur_secs: u64,
    ) -> Result<Value> {
        ensure_mounted(rootfs).await?;
        let body = json!({
            "jsonrpc": "2.0",
            "id": 1,
            "method": method,
            "params": params,
        })
        .to_string();
        let body_b64 = encode_base64(body.as_bytes());
        let mut header_flags = String::from(
            "-H 'Content-Type: application/json' -H 'Accept: application/json, text/event-stream'",
        );
        if let Some(sid) = self.http_sessions.lock().await.get(&cfg.server_key) {
            if !sid.is_empty() {
                header_flags.push_str(&format!(" -H 'Mcp-Session-Id: {}'", escape_sh_single(sid)));
            }
        }
        for (hk, hv) in &cfg.headers {
            header_flags.push_str(&format!(
                " -H '{}: {}'",
                escape_sh_single(hk),
                escape_sh_single(hv)
            ));
        }

        let inner = format!(
            "HDR=$(mktemp /tmp/mcp_hdr.XXXXXX); \
             BODY=$(mktemp /tmp/mcp_body.XXXXXX); \
             printf '%s' '{body_b64}' | base64 -d > \"$BODY\"; \
             curl -fsSL --max-time {dur_secs} -D \"$HDR\" {header_flags} --data-binary @\"$BODY\" '{}' </dev/null; \
             RC=$?; \
             printf '\\n__AGY_SID__='; \
             grep -i '^mcp-session-id:' \"$HDR\" | head -n 1 | cut -d: -f2- | tr -d '\\r\\n '; \
             rm -f \"$HDR\" \"$BODY\"; \
             exit $RC",
            escape_sh_single(&cfg.url)
        );
        let cmd = chroot_shell_cmd(rootfs, &inner);
        let (ok, out) = run_su(&cmd).await?;
        if !ok {
            bail!("HTTP MCP request failed: {out}");
        }
        let (raw_body, sid_part) = match out.rsplit_once("__AGY_SID__=") {
            Some((b, s)) => (b.trim(), s.trim()),
            None => (out.trim(), ""),
        };
        if !sid_part.is_empty() {
            self.http_sessions
                .lock()
                .await
                .insert(cfg.server_key.clone(), sid_part.to_string());
        }
        let json_val = parse_http_or_sse_json(raw_body)
            .ok_or_else(|| anyhow!("invalid MCP HTTP response"))?;
        if let Some(err) = json_val.get("error") {
            bail!("MCP HTTP error: {err}");
        }
        Ok(json_val.get("result").cloned().unwrap_or(Value::Null))
    }

    async fn send_server_rpc(
        &self,
        rootfs: &str,
        workspace: &str,
        server_key: &str,
        method: &str,
        params: Value,
        dur: Duration,
    ) -> Result<Value> {
        let cfg = {
            let guard = self.configs.lock().await;
            guard.get(server_key).cloned()
        };
        let cfg = match cfg {
            Some(c) => c,
            None => {
                let list = self.refresh_configs(rootfs, workspace).await?;
                list.into_iter()
                    .find(|c| c.server_key == server_key)
                    .ok_or_else(|| anyhow!("MCP server '{server_key}' not found or disabled"))?
            }
        };

        if !cfg.url.is_empty() {
            if !self.http_sessions.lock().await.contains_key(&cfg.server_key) {
                let _ = self
                    .http_rpc(
                        rootfs,
                        &cfg,
                        "initialize",
                        json!({
                            "protocolVersion": "2024-11-05",
                            "capabilities": {
                                "extensions": {
                                    "io.modelcontextprotocol/ui": {
                                        "mimeTypes": ["text/html;profile=mcp-app"]
                                    },
                                    "com.google.antigravity/ui": {
                                        "entrypoints": ["aux_pane", "global", "file"]
                                    }
                                }
                            },
                            "clientInfo": { "name": "Antigravity", "version": "4.0.0" }
                        }),
                        6,
                    )
                    .await;
            }
            return self
                .http_rpc(rootfs, &cfg, method, params, dur.as_secs().max(5))
                .await;
        }

        if cfg.command.is_empty() {
            bail!("MCP server '{server_key}' has neither command nor url");
        }
        let client = self.get_or_connect_stdio(rootfs, &cfg).await?;
        client.request(method, params, dur).await
    }

    pub async fn discover_apps(
        &self,
        rootfs: &str,
        workspace: &str,
    ) -> Result<Vec<McpAppToolInfo>> {
        let configs = self.refresh_configs(rootfs, workspace).await?;
        let mut apps = Vec::new();
        for cfg in configs {
            if cfg.command.is_empty() && cfg.url.is_empty() {
                continue;
            }
            let tools_res = if !cfg.url.is_empty() {
                let _ = self
                    .http_rpc(
                        rootfs,
                        &cfg,
                        "initialize",
                        json!({
                            "protocolVersion": "2024-11-05",
                            "capabilities": {
                                "extensions": {
                                    "io.modelcontextprotocol/ui": {
                                        "mimeTypes": ["text/html;profile=mcp-app"]
                                    },
                                    "com.google.antigravity/ui": {
                                        "entrypoints": ["aux_pane", "global", "file"]
                                    }
                                }
                            },
                            "clientInfo": { "name": "Antigravity", "version": "4.0.0" }
                        }),
                        5,
                    )
                    .await;
                self.http_rpc(rootfs, &cfg, "tools/list", json!({}), 5).await
            } else {
                match self.get_or_connect_stdio(rootfs, &cfg).await {
                    Ok(client) => client
                        .request("tools/list", json!({}), Duration::from_secs(5))
                        .await,
                    Err(e) => {
                        warn!("MCP stdio connect skipped for {}: {e:#}", cfg.server_key);
                        continue;
                    }
                }
            };

            let Ok(res) = tools_res else { continue };
            let Some(tools) = res.get("tools").and_then(|v| v.as_array()) else {
                continue;
            };
            for tool in tools {
                if let Some(parsed) = parse_mcp_app_tool(&cfg, tool) {
                    apps.push(parsed);
                }
            }
        }
        Ok(apps)
    }

    pub async fn read_resource(
        &self,
        rootfs: &str,
        workspace: &str,
        server_key: &str,
        uri: &str,
    ) -> Result<Value> {
        let res = self
            .send_server_rpc(
                rootfs,
                workspace,
                server_key,
                "resources/read",
                json!({ "uri": uri }),
                Duration::from_secs(12),
            )
            .await?;

        let item = res
            .get("contents")
            .and_then(|v| v.as_array())
            .and_then(|a| a.first())
            .cloned()
            .unwrap_or(Value::Null);

        let mime_type = item
            .get("mimeType")
            .and_then(|v| v.as_str())
            .unwrap_or("text/html;profile=mcp-app")
            .to_string();

        let html = if let Some(t) = item.get("text").and_then(|v| v.as_str()) {
            t.to_string()
        } else if let Some(blob) = item.get("blob").and_then(|v| v.as_str()) {
            let bytes = decode_base64(blob).unwrap_or_default();
            String::from_utf8_lossy(&bytes).to_string()
        } else {
            String::new()
        };

        let meta_ui = item
            .pointer("/_meta/ui")
            .or_else(|| res.pointer("/_meta/ui"))
            .cloned()
            .unwrap_or(Value::Null);

        let prefers_border = meta_ui
            .get("prefersBorder")
            .and_then(|v| v.as_bool())
            .unwrap_or(true);
        let csp = meta_ui.get("csp").cloned().unwrap_or(Value::Null);

        Ok(json!({
            "uri": uri,
            "mime_type": mime_type,
            "html": html,
            "prefers_border": prefers_border,
            "csp": csp,
        }))
    }

    pub async fn register_opaque_file(&self, path: &str) -> String {
        let trimmed = path.trim();
        let seq = self.opaque_counter.fetch_add(1, Ordering::SeqCst) + 1;
        let ts = SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .map(|d| d.as_secs())
            .unwrap_or(0);
        let name = trimmed
            .rsplit('/')
            .next()
            .filter(|s| !s.is_empty())
            .unwrap_or("file");
        let uri = format!("antigravity-file://{ts}-{seq}/{name}");
        self.opaque_files
            .lock()
            .await
            .insert(uri.clone(), trimmed.to_string());
        uri
    }

    pub async fn proxy_rpc(
        &self,
        rootfs: &str,
        workspace: &str,
        server_key: &str,
        method: &str,
        params: Value,
    ) -> Result<Value> {
        if method == "resources/read" {
            if let Some(uri) = params.get("uri").and_then(|v| v.as_str()) {
                if uri.starts_with("antigravity-file://") {
                    let path = self
                        .opaque_files
                        .lock()
                        .await
                        .get(uri)
                        .cloned()
                        .ok_or_else(|| anyhow!("unknown opaque file URI: {uri}"))?;
                    let bytes = read_chroot_file_bytes(rootfs, &path, 10 * 1024 * 1024).await?;
                    let b64 = encode_base64(&bytes);
                    return Ok(json!({
                        "contents": [{
                            "uri": uri,
                            "mimeType": "application/octet-stream",
                            "blob": b64,
                        }]
                    }));
                }
            }
        }

        if method == "com.google.antigravity/resources/write" {
            let uri = params
                .get("uri")
                .and_then(|v| v.as_str())
                .ok_or_else(|| anyhow!("missing uri"))?;
            let path = self
                .opaque_files
                .lock()
                .await
                .get(uri)
                .cloned()
                .ok_or_else(|| anyhow!("unknown opaque file URI: {uri}"))?;
            let bytes = if let Some(txt) = params.get("text").and_then(|v| v.as_str()) {
                txt.as_bytes().to_vec()
            } else if let Some(blob) = params.get("blob").and_then(|v| v.as_str()) {
                decode_base64(blob).ok_or_else(|| anyhow!("invalid base64 blob"))?
            } else {
                bail!("write requires text or blob");
            };
            if bytes.len() > 10 * 1024 * 1024 {
                bail!("file exceeds 10 MiB limit");
            }
            write_chroot_file_bytes(rootfs, &path, &bytes).await?;
            return Ok(json!({ "ok": true }));
        }

        self.send_server_rpc(
            rootfs,
            workspace,
            server_key,
            method,
            params,
            Duration::from_secs(30),
        )
        .await
    }

    pub async fn restart_server(&self, server_key: &str) {
        if let Some(client) = self.clients.lock().await.remove(server_key) {
            client.kill().await;
        }
        self.http_sessions.lock().await.remove(server_key);
    }
}

fn parse_http_or_sse_json(raw: &str) -> Option<Value> {
    if raw.starts_with('{') {
        if let Ok(v) = serde_json::from_str::<Value>(raw) {
            return Some(v);
        }
    }
    for line in raw.lines().rev() {
        let trimmed = line.trim();
        if let Some(data) = trimmed.strip_prefix("data:") {
            let payload = data.trim();
            if let Ok(v) = serde_json::from_str::<Value>(payload) {
                return Some(v);
            }
        }
    }
    None
}

fn parse_mcp_app_tool(cfg: &McpServerConfig, tool: &Value) -> Option<McpAppToolInfo> {
    let meta = tool.get("_meta")?;
    let resource_uri = meta
        .pointer("/ui/resourceUri")
        .or_else(|| meta.get("ui/resourceUri"))
        .and_then(|v| v.as_str())
        .map(str::trim)
        .filter(|s| s.starts_with("ui://"))?
        .to_string();

    let tool_name = tool.get("name")?.as_str()?.to_string();
    let title = tool
        .get("title")
        .or_else(|| tool.pointer("/annotations/title"))
        .and_then(|v| v.as_str())
        .unwrap_or(&tool_name)
        .to_string();
    let description = tool
        .get("description")
        .and_then(|v| v.as_str())
        .unwrap_or("")
        .to_string();

    let visibility = meta
        .pointer("/ui/visibility")
        .and_then(|v| v.as_array())
        .map(|arr| {
            arr.iter()
                .filter_map(|x| x.as_str().map(String::from))
                .collect()
        })
        .unwrap_or_default();

    let entrypoints = meta
        .pointer("/com.google.antigravity~1ui/entrypoints")
        .and_then(|v| v.as_array())
        .map(|arr| {
            arr.iter()
                .filter_map(|e| {
                    let tp = e.get("type")?.as_str()?.trim().to_string();
                    if tp != "aux_pane" && tp != "global" && tp != "file" {
                        return None;
                    }
                    let ep_title = e
                        .get("title")
                        .and_then(|v| v.as_str())
                        .unwrap_or("")
                        .trim()
                        .to_string();
                    let exts = e
                        .get("extensions")
                        .and_then(|v| v.as_array())
                        .map(|xs| {
                            xs.iter()
                                .filter_map(|x| x.as_str())
                                .map(|s| {
                                    let low = s.trim().to_ascii_lowercase();
                                    if low.starts_with('.') {
                                        low
                                    } else {
                                        format!(".{low}")
                                    }
                                })
                                .collect()
                        })
                        .unwrap_or_default();
                    Some(McpAppEntrypointInfo {
                        entrypoint_type: tp,
                        title: ep_title,
                        extensions: exts,
                    })
                })
                .collect()
        })
        .unwrap_or_default();

    Some(McpAppToolInfo {
        server_key: cfg.server_key.clone(),
        plugin_dir: cfg.plugin_dir.clone(),
        tool_name,
        title,
        description,
        resource_uri,
        visibility,
        entrypoints,
    })
}

async fn read_chroot_file_bytes(rootfs: &str, path: &str, max_bytes: usize) -> Result<Vec<u8>> {
    ensure_mounted(rootfs).await?;
    let esc = escape_sh_single(path);
    let inner = format!(
        "SZ=$(wc -c < '{esc}' 2>/dev/null || echo 0); \
         if [ \"$SZ\" -gt {max_bytes} ]; then echo '__TOO_LARGE__'; exit 1; fi; \
         base64 -w0 '{esc}' 2>/dev/null || base64 '{esc}'"
    );
    let cmd = chroot_shell_cmd(rootfs, &inner);
    let (ok, out) = run_su(&cmd).await?;
    if !ok || out.contains("__TOO_LARGE__") {
        bail!("读取文件失败或超过大小限制: {path}");
    }
    decode_base64(&out).ok_or_else(|| anyhow!("base64 decode failed"))
}

pub async fn write_chroot_file_bytes(rootfs: &str, path: &str, bytes: &[u8]) -> Result<()> {
    ensure_mounted(rootfs).await?;
    let esc = escape_sh_single(path);
    let inner = format!(
        "mkdir -p \"$(dirname '{esc}')\" && TMP=$(mktemp '{esc}.tmp.XXXXXX') && \
         cat > \"$TMP\" && mv -f \"$TMP\" '{esc}'"
    );
    let cmd = chroot_shell_cmd(rootfs, &inner);
    let mut child = Command::new("su")
        .args(["-M", "-c", &cmd])
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .stderr(Stdio::piped())
        .spawn()
        .context("failed to spawn su -M for file write")?;
    if let Some(mut stdin) = child.stdin.take() {
        stdin.write_all(bytes).await?;
        stdin.shutdown().await?;
    }
    let out = child.wait_with_output().await?;
    if !out.status.success() {
        let err = String::from_utf8_lossy(&out.stderr).trim().to_string();
        bail!("写入文件失败: {err}");
    }
    Ok(())
}
