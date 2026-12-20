use crate::acp::AcpSession;
use crate::chroot::{
    bootstrap_rootfs, chroot_shell_cmd, ensure_mounted, exec_in_chroot_stream,
    invalidate_mount_cache, probe_status, run_su, DEFAULT_ROOTFS, DEFAULT_WORKSPACE,
};
use crate::mcp_apps::McpAppHost;
use crate::plugins::{
    create_plugin, fetch_marketplace, import_plugins, install_plugin, mcp_add, mcp_remove,
    mcp_toggle, scan_customizations, toggle_plugin, uninstall_plugin, update_plugin_env,
    SidecarManager,
};
use crate::types::{AttachmentInput, CoreEvent, QuotaItem};
use crate::workspace::{
    git_review, list_artifacts, list_files, list_projects, read_file, run_terminal, write_file,
};
use axum::extract::ws::{Message, WebSocket, WebSocketUpgrade};
use axum::extract::{DefaultBodyLimit, Query, State};
use axum::http::StatusCode;
use axum::response::IntoResponse;
use axum::routing::{get, post};
use axum::{Json, Router};
use futures_util::{SinkExt, StreamExt};
use serde::{Deserialize, Serialize};
use serde_json::{json, Value};
use std::collections::HashMap;
use std::process::Stdio;
use std::sync::Arc;
use tokio::io::{AsyncBufReadExt, AsyncWriteExt, BufReader};
use tokio::process::{ChildStdin, Command};
use tokio::sync::{broadcast, Mutex};
use tower_http::cors::CorsLayer;

#[derive(Clone)]
pub struct AppState {
    pub rootfs: Arc<Mutex<String>>,
    pub workspace: Arc<Mutex<String>>,
    pub skip_permissions: Arc<Mutex<bool>>,
    pub session_start_lock: Arc<Mutex<()>>,
    pub session: Arc<Mutex<Option<Arc<AcpSession>>>>,
    pub login_stdin: Arc<Mutex<Option<ChildStdin>>>,
    pub events: broadcast::Sender<CoreEvent>,
    pub sidecars: SidecarManager,
    pub mcp_apps: McpAppHost,
}

impl AppState {
    pub fn new() -> Self {
        let (events, _) = broadcast::channel(4096);
        Self {
            rootfs: Arc::new(Mutex::new(DEFAULT_ROOTFS.to_string())),
            workspace: Arc::new(Mutex::new(DEFAULT_WORKSPACE.to_string())),
            skip_permissions: Arc::new(Mutex::new(false)),
            session_start_lock: Arc::new(Mutex::new(())),
            session: Arc::new(Mutex::new(None)),
            login_stdin: Arc::new(Mutex::new(None)),
            events,
            sidecars: SidecarManager::default(),
            mcp_apps: McpAppHost::default(),
        }
    }
}

/// Ensures a live `agy acp` process exists, auto-starting it on demand (single-flight).
pub async fn ensure_live_session(state: &AppState) -> anyhow::Result<Arc<AcpSession>> {
    {
        let mut guard = state.session.lock().await;
        if let Some(ref s) = *guard {
            if s.is_alive() {
                return Ok(Arc::clone(s));
            }
        }
        *guard = None;
    }

    let _start_guard = state.session_start_lock.lock().await;
    {
        let mut guard = state.session.lock().await;
        if let Some(ref s) = *guard {
            if s.is_alive() {
                return Ok(Arc::clone(s));
            }
        }
        *guard = None;
    }

    let rootfs = state.rootfs.lock().await.clone();
    let workspace = state.workspace.lock().await.clone();
    let skip_perms = *state.skip_permissions.lock().await;
    let sess = AcpSession::start(&rootfs, &workspace, skip_perms, state.events.clone()).await?;
    *state.session.lock().await = Some(Arc::clone(&sess));
    Ok(sess)
}

pub fn build_router(state: AppState) -> Router {
    Router::new()
        .route("/api/health", get(|| async { Json(json!({"ok": true})) }))
        .route("/api/status", get(get_status))
        .route("/api/quota", get(get_quota))
        .route("/api/rootfs/bootstrap", post(post_bootstrap))
        .route("/api/chroot/mount", post(post_mount))
        .route("/api/chroot/exec", post(post_chroot_exec))
        .route("/api/auth/start", post(post_auth_start))
        .route("/api/auth/submit", post(post_auth_submit))
        .route("/api/sessions", get(get_sessions))
        .route("/api/session/start", post(post_session_start))
        .route("/api/session/new", post(post_session_new))
        .route("/api/session/load", post(post_session_load))
        .route("/api/session/meta", get(get_session_meta))
        .route("/api/session/model", post(post_session_model))
        .route("/api/session/mode", post(post_session_mode))
        .route("/api/orchestrator", get(get_orchestrator).post(post_orchestrator))
        .route("/api/session/prompt", post(post_session_prompt))
        .route("/api/session/permission", post(post_session_permission))
        .route("/api/session/cancel", post(post_session_cancel))
        // Customizations, Plugins, Marketplace, MCP & Sidecars
        .route("/api/customizations", get(get_customizations))
        .route("/api/marketplace", get(get_marketplace))
        .route("/api/plugins/install", post(post_plugin_install))
        .route("/api/plugins/uninstall", post(post_plugin_uninstall))
        .route("/api/plugins/toggle", post(post_plugin_toggle))
        .route("/api/plugins/create", post(post_plugin_create))
        .route("/api/plugins/env", post(post_plugin_env))
        .route("/api/plugins/import", post(post_plugin_import))
        .route("/api/mcp/add", post(post_mcp_add))
        .route("/api/mcp/remove", post(post_mcp_remove))
        .route("/api/mcp/toggle", post(post_mcp_toggle))
        .route("/api/sidecar/start", post(post_sidecar_start))
        // MCP Apps Host
        .route("/api/mcp-apps/discover", get(get_mcp_apps_discover))
        .route("/api/mcp-apps/resource", get(get_mcp_apps_resource))
        .route("/api/mcp-apps/rpc", post(post_mcp_apps_rpc))
        .route("/api/mcp-apps/restart", post(post_mcp_apps_restart))
        .route("/api/mcp-apps/register-file", post(post_mcp_apps_register_file))
        // Workspace & Side Panel Utilities
        .route("/api/workspace/files", get(get_workspace_files))
        .route("/api/workspace/file", get(get_workspace_file).post(post_workspace_file))
        .route("/api/workspace/git-review", get(get_workspace_git_review))
        .route("/api/workspace/artifacts", get(get_workspace_artifacts))
        .route("/api/workspace/projects", get(get_workspace_projects))
        .route("/api/terminal/run", post(post_terminal_run))
        .route("/ws", get(ws_handler))
        .layer(DefaultBodyLimit::max(64 * 1024 * 1024))
        .layer(CorsLayer::permissive())
        .with_state(state)
}

async fn get_status(State(state): State<AppState>) -> impl IntoResponse {
    let rootfs = state.rootfs.lock().await.clone();
    let workspace = state.workspace.lock().await.clone();
    let session_id = {
        let mut guard = state.session.lock().await;
        if let Some(ref s) = *guard {
            if s.is_alive() {
                Some(s.session_id.clone())
            } else {
                *guard = None;
                None
            }
        } else {
            None
        }
    };
    let status = probe_status(&rootfs, &workspace, session_id).await;
    Json(status)
}

async fn get_quota(State(state): State<AppState>) -> impl IntoResponse {
    let rootfs = state.rootfs.lock().await.clone();
    if let Err(e) = ensure_mounted(&rootfs).await {
        return (
            StatusCode::INTERNAL_SERVER_ERROR,
            Json(json!({ "error": format!("{e:#}"), "items": [] })),
        );
    }

    // Primary: structured JSON output with stdin closed so agy never hangs waiting for TTY/stdin.
    let json_cmd = chroot_shell_cmd(&rootfs, "agy usage --json </dev/null 2>/dev/null");
    let mut raw_combined = String::new();
    let mut err_diag: Option<String> = None;

    match run_su(&json_cmd).await {
        Ok((ok, out)) => {
            raw_combined = out.clone();
            if let Some(items) = parse_quota_json(&out) {
                if !items.is_empty() {
                    return (
                        StatusCode::OK,
                        Json(json!({ "ok": true, "items": items, "raw": out })),
                    );
                }
            }
            // Fallback: if JSON returned a plain text `response` field, try parsing it.
            if let Some(json_start) = out.find('{') {
                if let Ok(v) = serde_json::from_str::<Value>(&out[json_start..]) {
                    if let Some(resp_text) = v.get("response").and_then(|r| r.as_str()) {
                        let items = parse_quota_text(resp_text);
                        if !items.is_empty() {
                            return (
                                StatusCode::OK,
                                Json(json!({ "ok": true, "items": items, "raw": resp_text })),
                            );
                        }
                    }
                    if let Some(err_s) = v.get("error").and_then(|e| e.as_str()) {
                        err_diag = Some(err_s.to_string());
                    }
                }
            }
            if !ok && err_diag.is_none() && !out.trim().is_empty() {
                err_diag = Some(out.trim().to_string());
            }
        }
        Err(e) => {
            err_diag = Some(format!("{e:#}"));
        }
    }

    // Fallback: `agy -p /usage </dev/null 2>&1` TSV or multi-space text table.
    let text_cmd = chroot_shell_cmd(&rootfs, "agy -p /usage </dev/null 2>&1");
    match run_su(&text_cmd).await {
        Ok((ok, out)) => {
            let items = parse_quota_text(&out);
            if !items.is_empty() {
                return (
                    StatusCode::OK,
                    Json(json!({ "ok": true, "items": items, "raw": out })),
                );
            }
            let fallback_err = if !out.trim().is_empty() {
                out.lines()
                    .filter(|l| !l.trim().is_empty())
                    .take(3)
                    .collect::<Vec<_>>()
                    .join(" | ")
            } else {
                err_diag.unwrap_or_else(|| "未返回任何配额数据".to_string())
            };
            (
                StatusCode::OK,
                Json(json!({
                    "ok": ok && !items.is_empty(),
                    "items": items,
                    "error": fallback_err,
                    "raw": if raw_combined.is_empty() { out } else { raw_combined },
                })),
            )
        }
        Err(e) => (
            StatusCode::OK,
            Json(json!({
                "ok": false,
                "items": [],
                "error": format!("{e:#}"),
                "raw": raw_combined,
            })),
        ),
    }
}

fn parse_quota_json(out: &str) -> Option<Vec<QuotaItem>> {
    let start = out.find('{')?;
    let v: Value = serde_json::from_str(&out[start..]).ok()?;
    let groups = v.pointer("/command/data/groups")?.as_array()?;
    let mut items = Vec::new();
    for g in groups {
        let group = g
            .get("name")
            .and_then(|x| x.as_str())
            .unwrap_or("Model Quota")
            .trim()
            .to_string();
        let Some(buckets) = g.get("buckets").and_then(|x| x.as_array()) else {
            continue;
        };
        for b in buckets {
            let limit_name = b
                .get("name")
                .and_then(|x| x.as_str())
                .unwrap_or("Limit")
                .trim()
                .to_string();
            let window = b
                .get("window")
                .and_then(|x| x.as_str())
                .unwrap_or("")
                .trim()
                .to_string();
            let disabled = b.get("disabled").and_then(|x| x.as_bool()).unwrap_or(false);
            let frac = b.get("remaining_fraction").and_then(|x| x.as_f64());
            let remaining = if disabled {
                "disabled".to_string()
            } else if let Some(f) = frac {
                format!("{}%", (f.clamp(0.0, 1.0) * 100.0).round() as i64)
            } else {
                "--".to_string()
            };
            let percent = if disabled {
                None
            } else {
                frac.map(|f| f.clamp(0.0, 1.0))
            };
            let reset_at = b
                .get("reset_time")
                .and_then(|x| x.as_str())
                .unwrap_or("")
                .trim()
                .to_string();
            let description = b
                .get("description")
                .and_then(|x| x.as_str())
                .unwrap_or("")
                .trim()
                .to_string();
            items.push(QuotaItem {
                group: group.clone(),
                limit_name,
                remaining,
                percent,
                reset_at,
                window,
                disabled,
                description,
            });
        }
    }
    Some(items)
}

fn strip_ansi(input: &str) -> String {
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

fn parse_quota_text(out: &str) -> Vec<QuotaItem> {
    let mut items = Vec::new();
    for raw_line in out.lines() {
        let segment = raw_line.rsplit('\r').next().unwrap_or(raw_line);
        let cleaned = strip_ansi(segment);
        let trimmed = cleaned.trim();
        if trimmed.is_empty()
            || trimmed.eq_ignore_ascii_case("quota:")
            || trimmed.contains("Fetching usage")
        {
            continue;
        }
        let parts: Vec<String> = if trimmed.contains('\t') {
            trimmed
                .split('\t')
                .map(|s| s.trim().to_string())
                .collect()
        } else {
            // Split runs of 2+ spaces cleanly.
            let mut cols = Vec::new();
            let mut cur = String::new();
            let mut space_run = 0usize;
            for ch in trimmed.chars() {
                if ch == ' ' {
                    space_run += 1;
                } else {
                    if space_run >= 2 && !cur.is_empty() {
                        cols.push(cur.trim().to_string());
                        cur.clear();
                    } else if space_run == 1 && !cur.is_empty() {
                        cur.push(' ');
                    }
                    space_run = 0;
                    cur.push(ch);
                }
            }
            if !cur.trim().is_empty() {
                cols.push(cur.trim().to_string());
            }
            cols
        };
        if parts.len() >= 3 {
            let group = parts[0].clone();
            let limit_name = parts[1].clone();
            let remaining = parts[2].clone();
            let reset_at = parts.get(3).cloned().unwrap_or_default();
            let disabled = remaining.eq_ignore_ascii_case("disabled");
            let percent = if disabled {
                None
            } else {
                remaining
                    .strip_suffix('%')
                    .and_then(|s| s.trim().parse::<f64>().ok())
                    .map(|v| (v / 100.0).clamp(0.0, 1.0))
            };
            let lower_limit = limit_name.to_lowercase();
            let window = if lower_limit.contains("five hour") || lower_limit.contains("5h") {
                "5h".to_string()
            } else if lower_limit.contains("weekly") {
                "weekly".to_string()
            } else {
                String::new()
            };
            items.push(QuotaItem {
                group,
                limit_name,
                remaining,
                percent,
                reset_at,
                window,
                disabled,
                description: String::new(),
            });
        }
    }
    items
}

#[derive(Deserialize)]
struct BootstrapReq {
    tarball_url: Option<String>,
    rootfs_path: Option<String>,
}

async fn post_bootstrap(
    State(state): State<AppState>,
    Json(req): Json<BootstrapReq>,
) -> impl IntoResponse {
    if let Some(p) = req.rootfs_path.filter(|s| !s.trim().is_empty()) {
        *state.rootfs.lock().await = p;
    }
    let rootfs = state.rootfs.lock().await.clone();
    let tx = state.events.clone();
    let url = req.tarball_url.clone();

    tokio::spawn(async move {
        if let Err(e) = bootstrap_rootfs(&rootfs, url.as_deref(), &tx).await {
            let _ = tx.send(CoreEvent::Error {
                message: format!("Rootfs bootstrap failed: {e:#}"),
            });
        } else {
            let status = probe_status(&rootfs, DEFAULT_WORKSPACE, None).await;
            let _ = tx.send(CoreEvent::StatusChanged { status });
        }
    });

    (StatusCode::ACCEPTED, Json(json!({"started": true})))
}

async fn post_mount(State(state): State<AppState>) -> impl IntoResponse {
    let rootfs = state.rootfs.lock().await.clone();
    invalidate_mount_cache();
    match ensure_mounted(&rootfs).await {
        Ok(()) => (StatusCode::OK, Json(json!({"mounted": true}))),
        Err(e) => (
            StatusCode::INTERNAL_SERVER_ERROR,
            Json(json!({"error": format!("{e:#}")})),
        ),
    }
}

#[derive(Deserialize)]
struct ExecReq {
    cmd: String,
}

async fn post_chroot_exec(
    State(state): State<AppState>,
    Json(req): Json<ExecReq>,
) -> impl IntoResponse {
    let rootfs = state.rootfs.lock().await.clone();
    let tx = state.events.clone();
    let cmd = req.cmd;

    tokio::spawn(async move {
        let _ = tx.send(CoreEvent::SetupLog {
            line: format!("$ {cmd}"),
        });
        if let Err(e) = exec_in_chroot_stream(&rootfs, &cmd, &tx).await {
            let _ = tx.send(CoreEvent::Error {
                message: format!("Command failed: {e:#}"),
            });
        } else {
            let _ = tx.send(CoreEvent::SetupLog {
                line: "[done]".to_string(),
            });
        }
    });

    (StatusCode::ACCEPTED, Json(json!({"started": true})))
}

async fn post_auth_start(State(state): State<AppState>) -> impl IntoResponse {
    let rootfs = state.rootfs.lock().await.clone();
    if let Err(e) = ensure_mounted(&rootfs).await {
        return (
            StatusCode::INTERNAL_SERVER_ERROR,
            Json(json!({"error": format!("{e:#}")})),
        );
    }

    let wrapped = chroot_shell_cmd(&rootfs, "agy acp --login");
    let mut child = match Command::new("su")
        .args(["-M", "-c", &wrapped])
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .stderr(Stdio::piped())
        .spawn()
    {
        Ok(c) => c,
        Err(e) => {
            return (
                StatusCode::INTERNAL_SERVER_ERROR,
                Json(json!({"error": format!("failed to spawn agy acp --login: {e}")})),
            );
        }
    };

    let stdin = child.stdin.take();
    *state.login_stdin.lock().await = stdin;

    let stdout = child.stdout.take();
    let stderr = child.stderr.take();
    let tx_out = state.events.clone();
    let tx_err = state.events.clone();
    let login_stdin_arc = Arc::clone(&state.login_stdin);

    tokio::spawn(async move {
        if let Some(out) = stdout {
            let mut lines = BufReader::new(out).lines();
            while let Ok(Some(line)) = lines.next_line().await {
                let trimmed = line.trim();
                if trimmed.starts_with("https://accounts.google.com/") {
                    let _ = tx_out.send(CoreEvent::LoginUrl {
                        url: trimmed.to_string(),
                    });
                }
                let _ = tx_out.send(CoreEvent::SetupLog { line });
            }
        }
    });

    tokio::spawn(async move {
        if let Some(err) = stderr {
            let mut lines = BufReader::new(err).lines();
            while let Ok(Some(line)) = lines.next_line().await {
                let trimmed = line.trim();
                if trimmed.starts_with("https://accounts.google.com/") {
                    let _ = tx_err.send(CoreEvent::LoginUrl {
                        url: trimmed.to_string(),
                    });
                }
                let _ = tx_err.send(CoreEvent::SetupLog {
                    line: format!("[login] {line}"),
                });
            }
        }
        let status = child.wait().await;
        *login_stdin_arc.lock().await = None;
        let _ = tx_err.send(CoreEvent::SetupLog {
            line: format!("[login exited: {:?}]", status.map(|s| s.code())),
        });
    });

    (StatusCode::ACCEPTED, Json(json!({"started": true})))
}

#[derive(Deserialize)]
struct AuthSubmitReq {
    code: String,
}

async fn post_auth_submit(
    State(state): State<AppState>,
    Json(req): Json<AuthSubmitReq>,
) -> impl IntoResponse {
    let mut guard = state.login_stdin.lock().await;
    let Some(stdin) = guard.as_mut() else {
        return (
            StatusCode::BAD_REQUEST,
            Json(json!({"error": "No active login process. Tap Login Google first."})),
        );
    };
    let line = format!("{}\n", req.code.trim());
    if let Err(e) = stdin.write_all(line.as_bytes()).await {
        return (
            StatusCode::INTERNAL_SERVER_ERROR,
            Json(json!({"error": format!("write failed: {e}")})),
        );
    }
    let _ = stdin.flush().await;
    let _ = state.events.send(CoreEvent::SetupLog {
        line: "[auth code sent to agy acp --login]".to_string(),
    });
    (StatusCode::OK, Json(json!({"submitted": true})))
}

#[derive(Deserialize)]
struct StartSessionReq {
    workspace: Option<String>,
    skip_permissions: Option<bool>,
}

async fn post_session_start(
    State(state): State<AppState>,
    Json(req): Json<StartSessionReq>,
) -> impl IntoResponse {
    let _start_guard = state.session_start_lock.lock().await;
    let rootfs = state.rootfs.lock().await.clone();
    if let Some(ws) = req.workspace.filter(|s| !s.trim().is_empty()) {
        *state.workspace.lock().await = ws;
    }
    let workspace = state.workspace.lock().await.clone();
    if let Some(sp) = req.skip_permissions {
        *state.skip_permissions.lock().await = sp;
    }
    let skip_perms = *state.skip_permissions.lock().await;

    // Stop any previous session
    if let Some(prev) = state.session.lock().await.take() {
        prev.stop().await;
    }

    match AcpSession::start(&rootfs, &workspace, skip_perms, state.events.clone()).await {
        Ok(sess) => {
            let meta = sess.get_meta().await;
            *state.session.lock().await = Some(sess);
            (StatusCode::OK, Json(json!({ "meta": meta })))
        }
        Err(e) => (
            StatusCode::INTERNAL_SERVER_ERROR,
            Json(json!({"error": format!("{e:#}")})),
        ),
    }
}

async fn get_sessions(State(state): State<AppState>) -> impl IntoResponse {
    let sess = match ensure_live_session(&state).await {
        Ok(s) => s,
        Err(_) => return (StatusCode::OK, Json(json!({ "sessions": [] }))),
    };
    match sess.list_sessions().await {
        Ok(list) => (StatusCode::OK, Json(json!({ "sessions": list }))),
        Err(e) => (
            StatusCode::INTERNAL_SERVER_ERROR,
            Json(json!({ "error": format!("{e:#}") })),
        ),
    }
}

#[derive(Deserialize)]
struct NewSessionReq {
    workspace: Option<String>,
}

async fn post_session_new(
    State(state): State<AppState>,
    Json(req): Json<NewSessionReq>,
) -> impl IntoResponse {
    if let Some(ws) = req.workspace.filter(|s| !s.trim().is_empty()) {
        *state.workspace.lock().await = ws;
    }
    let workspace = state.workspace.lock().await.clone();
    let sess = match ensure_live_session(&state).await {
        Ok(s) => s,
        Err(e) => {
            return (
                StatusCode::INTERNAL_SERVER_ERROR,
                Json(json!({"error": format!("{e:#}")})),
            );
        }
    };
    match sess.new_session(&workspace, &state.events).await {
        Ok(meta) => (StatusCode::OK, Json(json!({ "meta": meta }))),
        Err(e) => (
            StatusCode::INTERNAL_SERVER_ERROR,
            Json(json!({"error": format!("{e:#}")})),
        ),
    }
}

#[derive(Deserialize)]
struct LoadSessionReq {
    session_id: String,
    cwd: Option<String>,
}

async fn post_session_load(
    State(state): State<AppState>,
    Json(req): Json<LoadSessionReq>,
) -> impl IntoResponse {
    let fallback_ws = state.workspace.lock().await.clone();
    let cwd = req
        .cwd
        .filter(|s| !s.trim().is_empty())
        .unwrap_or(fallback_ws);
    let sess = match ensure_live_session(&state).await {
        Ok(s) => s,
        Err(e) => {
            return (
                StatusCode::INTERNAL_SERVER_ERROR,
                Json(json!({"error": format!("{e:#}")})),
            );
        }
    };
    match sess.load_session(&req.session_id, &cwd, &state.events).await {
        Ok(snapshot) => (StatusCode::OK, Json(json!(snapshot))),
        Err(e) => (
            StatusCode::INTERNAL_SERVER_ERROR,
            Json(json!({"error": format!("{e:#}")})),
        ),
    }
}

async fn get_session_meta(State(state): State<AppState>) -> impl IntoResponse {
    match ensure_live_session(&state).await {
        Ok(s) => (StatusCode::OK, Json(json!({ "meta": s.get_meta().await }))),
        Err(e) => (
            StatusCode::SERVICE_UNAVAILABLE,
            Json(json!({ "error": format!("{e:#}") })),
        ),
    }
}

#[derive(Deserialize)]
struct SetModelReq {
    model_id: String,
}

async fn post_session_model(
    State(state): State<AppState>,
    Json(req): Json<SetModelReq>,
) -> impl IntoResponse {
    let sess = match ensure_live_session(&state).await {
        Ok(s) => s,
        Err(e) => {
            return (
                StatusCode::INTERNAL_SERVER_ERROR,
                Json(json!({"error": format!("{e:#}")})),
            );
        }
    };
    match sess.set_model(&req.model_id).await {
        Ok(meta) => (StatusCode::OK, Json(json!({ "meta": meta }))),
        Err(e) => (
            StatusCode::INTERNAL_SERVER_ERROR,
            Json(json!({"error": format!("{e:#}")})),
        ),
    }
}

#[derive(Deserialize)]
struct SetModeReq {
    mode_id: String,
}

async fn post_session_mode(
    State(state): State<AppState>,
    Json(req): Json<SetModeReq>,
) -> impl IntoResponse {
    let sess = match ensure_live_session(&state).await {
        Ok(s) => s,
        Err(e) => {
            return (
                StatusCode::INTERNAL_SERVER_ERROR,
                Json(json!({"error": format!("{e:#}")})),
            );
        }
    };
    match sess.set_mode(&req.mode_id).await {
        Ok(meta) => (StatusCode::OK, Json(json!({ "meta": meta }))),
        Err(e) => (
            StatusCode::INTERNAL_SERVER_ERROR,
            Json(json!({"error": format!("{e:#}")})),
        ),
    }
}

#[derive(Deserialize)]
struct PromptReq {
    text: String,
    #[serde(default)]
    attachments: Vec<AttachmentInput>,
}

async fn post_session_prompt(
    State(state): State<AppState>,
    Json(req): Json<PromptReq>,
) -> impl IntoResponse {
    let sess = match ensure_live_session(&state).await {
        Ok(s) => s,
        Err(e) => {
            return (
                StatusCode::INTERNAL_SERVER_ERROR,
                Json(json!({"error": format!("{e:#}")})),
            );
        }
    };

    let tx = state.events.clone();
    tokio::spawn(async move {
        let _ = sess.prompt(&req.text, req.attachments, tx).await;
    });

    (StatusCode::ACCEPTED, Json(json!({"accepted": true})))
}

#[derive(Deserialize)]
struct PermissionReq {
    rpc_id: Value,
    option_id: Option<String>,
}

async fn post_session_permission(
    State(state): State<AppState>,
    Json(req): Json<PermissionReq>,
) -> impl IntoResponse {
    let sess = state.session.lock().await.clone();
    let Some(sess) = sess else {
        return (
            StatusCode::BAD_REQUEST,
            Json(json!({"error": "No active ACP session"})),
        );
    };
    match sess.respond_permission(req.rpc_id, req.option_id).await {
        Ok(()) => (StatusCode::OK, Json(json!({"ok": true}))),
        Err(e) => (
            StatusCode::INTERNAL_SERVER_ERROR,
            Json(json!({"error": format!("{e:#}")})),
        ),
    }
}

async fn post_session_cancel(State(state): State<AppState>) -> impl IntoResponse {
    let sess = state.session.lock().await.clone();
    if let Some(sess) = sess {
        let _ = sess.cancel().await;
    }
    Json(json!({"cancelled": true}))
}

async fn ws_handler(ws: WebSocketUpgrade, State(state): State<AppState>) -> impl IntoResponse {
    ws.on_upgrade(move |socket| handle_socket(socket, state))
}

async fn handle_socket(socket: WebSocket, state: AppState) {
    let (mut sender, mut receiver) = socket.split();
    let mut rx = state.events.subscribe();

    let send_task = tokio::spawn(async move {
        while let Ok(evt) = rx.recv().await {
            if let Ok(txt) = serde_json::to_string(&evt) {
                if sender.send(Message::Text(txt)).await.is_err() {
                    break;
                }
            }
        }
    });

    while let Some(Ok(msg)) = receiver.next().await {
        if matches!(msg, Message::Close(_)) {
            break;
        }
    }
    send_task.abort();
}

// --- Customizations, Plugins, Marketplace & Sidecars Handlers ---

#[derive(Deserialize)]
struct WorkspaceQuery {
    workspace: Option<String>,
}

async fn get_customizations(
    State(state): State<AppState>,
    Query(q): Query<WorkspaceQuery>,
) -> impl IntoResponse {
    let rootfs = state.rootfs.lock().await.clone();
    let ws = match q.workspace.filter(|s| !s.trim().is_empty()) {
        Some(w) => w,
        None => state.workspace.lock().await.clone(),
    };
    match scan_customizations(&rootfs, &ws).await {
        Ok(snap) => (StatusCode::OK, Json(json!(snap))),
        Err(e) => (
            StatusCode::OK,
            Json(json!({
                "plugins": [],
                "skills": [],
                "rules": [],
                "mcp_servers": [],
                "error": format!("{e:#}"),
            })),
        ),
    }
}

#[derive(Deserialize)]
struct MarketplaceQuery {
    refresh: Option<bool>,
}

async fn get_marketplace(
    State(state): State<AppState>,
    Query(q): Query<MarketplaceQuery>,
) -> impl IntoResponse {
    let rootfs = state.rootfs.lock().await.clone();
    let force = q.refresh.unwrap_or(false);
    match fetch_marketplace(&rootfs, force).await {
        Ok(items) => (StatusCode::OK, Json(json!({ "plugins": items }))),
        Err(e) => (
            StatusCode::OK,
            Json(json!({ "plugins": [], "error": format!("{e:#}") })),
        ),
    }
}

#[derive(Deserialize)]
struct PluginInstallReq {
    target: String,
}

async fn post_plugin_install(
    State(state): State<AppState>,
    Json(req): Json<PluginInstallReq>,
) -> impl IntoResponse {
    let rootfs = state.rootfs.lock().await.clone();
    match install_plugin(&rootfs, &req.target).await {
        Ok(out) => (StatusCode::OK, Json(json!({ "ok": true, "output": out }))),
        Err(e) => (
            StatusCode::INTERNAL_SERVER_ERROR,
            Json(json!({ "ok": false, "error": format!("{e:#}") })),
        ),
    }
}

#[derive(Deserialize)]
struct PluginUninstallReq {
    name: String,
}

async fn post_plugin_uninstall(
    State(state): State<AppState>,
    Json(req): Json<PluginUninstallReq>,
) -> impl IntoResponse {
    let rootfs = state.rootfs.lock().await.clone();
    match uninstall_plugin(&rootfs, &req.name).await {
        Ok(out) => (StatusCode::OK, Json(json!({ "ok": true, "output": out }))),
        Err(e) => (
            StatusCode::INTERNAL_SERVER_ERROR,
            Json(json!({ "ok": false, "error": format!("{e:#}") })),
        ),
    }
}

#[derive(Deserialize)]
struct PluginToggleReq {
    dir: String,
    enabled: bool,
}

async fn post_plugin_toggle(
    State(state): State<AppState>,
    Json(req): Json<PluginToggleReq>,
) -> impl IntoResponse {
    let rootfs = state.rootfs.lock().await.clone();
    match toggle_plugin(&rootfs, &req.dir, req.enabled).await {
        Ok(out) => (StatusCode::OK, Json(json!({ "ok": true, "output": out }))),
        Err(e) => (
            StatusCode::INTERNAL_SERVER_ERROR,
            Json(json!({ "ok": false, "error": format!("{e:#}") })),
        ),
    }
}

#[derive(Deserialize)]
struct PluginCreateReq {
    name: String,
    #[serde(default)]
    display_name: String,
    #[serde(default)]
    description: String,
}

async fn post_plugin_create(
    State(state): State<AppState>,
    Json(req): Json<PluginCreateReq>,
) -> impl IntoResponse {
    let rootfs = state.rootfs.lock().await.clone();
    match create_plugin(&rootfs, &req.name, &req.display_name, &req.description).await {
        Ok(path) => (StatusCode::OK, Json(json!({ "ok": true, "path": path }))),
        Err(e) => (
            StatusCode::INTERNAL_SERVER_ERROR,
            Json(json!({ "ok": false, "error": format!("{e:#}") })),
        ),
    }
}

#[derive(Deserialize)]
struct PluginEnvReq {
    plugin_path: String,
    server_key: String,
    env: HashMap<String, String>,
}

async fn post_plugin_env(
    State(state): State<AppState>,
    Json(req): Json<PluginEnvReq>,
) -> impl IntoResponse {
    let rootfs = state.rootfs.lock().await.clone();
    match update_plugin_env(&rootfs, &req.plugin_path, &req.server_key, &req.env).await {
        Ok(_) => (StatusCode::OK, Json(json!({ "ok": true }))),
        Err(e) => (
            StatusCode::INTERNAL_SERVER_ERROR,
            Json(json!({ "ok": false, "error": format!("{e:#}") })),
        ),
    }
}

#[derive(Deserialize)]
struct PluginImportReq {
    source: Option<String>,
}

async fn post_plugin_import(
    State(state): State<AppState>,
    Json(req): Json<PluginImportReq>,
) -> impl IntoResponse {
    let rootfs = state.rootfs.lock().await.clone();
    match import_plugins(&rootfs, req.source.as_deref()).await {
        Ok(out) => (StatusCode::OK, Json(json!({ "ok": true, "output": out }))),
        Err(e) => (
            StatusCode::INTERNAL_SERVER_ERROR,
            Json(json!({ "ok": false, "error": format!("{e:#}") })),
        ),
    }
}

#[derive(Deserialize)]
struct McpAddReq {
    name: String,
    #[serde(default)]
    command: String,
    #[serde(default)]
    args: Vec<String>,
    #[serde(default)]
    url: String,
    #[serde(default)]
    env: HashMap<String, String>,
}

async fn post_mcp_add(
    State(state): State<AppState>,
    Json(req): Json<McpAddReq>,
) -> impl IntoResponse {
    let rootfs = state.rootfs.lock().await.clone();
    match mcp_add(&rootfs, &req.name, &req.command, &req.args, &req.url, &req.env).await {
        Ok(_) => (StatusCode::OK, Json(json!({ "ok": true }))),
        Err(e) => (
            StatusCode::INTERNAL_SERVER_ERROR,
            Json(json!({ "ok": false, "error": format!("{e:#}") })),
        ),
    }
}

#[derive(Deserialize)]
struct McpNameReq {
    name: String,
}

async fn post_mcp_remove(
    State(state): State<AppState>,
    Json(req): Json<McpNameReq>,
) -> impl IntoResponse {
    let rootfs = state.rootfs.lock().await.clone();
    match mcp_remove(&rootfs, &req.name).await {
        Ok(_) => (StatusCode::OK, Json(json!({ "ok": true }))),
        Err(e) => (
            StatusCode::INTERNAL_SERVER_ERROR,
            Json(json!({ "ok": false, "error": format!("{e:#}") })),
        ),
    }
}

#[derive(Deserialize)]
struct McpToggleReq {
    name: String,
    enabled: bool,
}

async fn post_mcp_toggle(
    State(state): State<AppState>,
    Json(req): Json<McpToggleReq>,
) -> impl IntoResponse {
    let rootfs = state.rootfs.lock().await.clone();
    match mcp_toggle(&rootfs, &req.name, req.enabled).await {
        Ok(_) => (StatusCode::OK, Json(json!({ "ok": true }))),
        Err(e) => (
            StatusCode::INTERNAL_SERVER_ERROR,
            Json(json!({ "ok": false, "error": format!("{e:#}") })),
        ),
    }
}

#[derive(Deserialize)]
struct SidecarStartReq {
    sidecar_id: String,
    sidecar_dir: String,
    #[serde(default)]
    view_path: String,
    session_id: Option<String>,
}

async fn post_sidecar_start(
    State(state): State<AppState>,
    Json(req): Json<SidecarStartReq>,
) -> impl IntoResponse {
    let rootfs = state.rootfs.lock().await.clone();
    let sess_id = match req.session_id.filter(|s| !s.trim().is_empty()) {
        Some(s) => Some(s),
        None => state
            .session
            .lock()
            .await
            .as_ref()
            .map(|s| s.session_id.clone()),
    };
    match state
        .sidecars
        .start_sidecar(
            &rootfs,
            &req.sidecar_id,
            &req.sidecar_dir,
            &req.view_path,
            sess_id.as_deref(),
        )
        .await
    {
        Ok(url) => (StatusCode::OK, Json(json!({ "ok": true, "url": url }))),
        Err(e) => (
            StatusCode::INTERNAL_SERVER_ERROR,
            Json(json!({ "ok": false, "error": format!("{e:#}") })),
        ),
    }
}

// --- MCP Apps Host Handlers ---

async fn get_mcp_apps_discover(
    State(state): State<AppState>,
    Query(q): Query<WorkspaceQuery>,
) -> impl IntoResponse {
    let rootfs = state.rootfs.lock().await.clone();
    let ws = match q.workspace.filter(|s| !s.trim().is_empty()) {
        Some(w) => w,
        None => state.workspace.lock().await.clone(),
    };
    match state.mcp_apps.discover_apps(&rootfs, &ws).await {
        Ok(apps) => (StatusCode::OK, Json(json!({ "apps": apps }))),
        Err(e) => (
            StatusCode::OK,
            Json(json!({ "apps": [], "error": format!("{e:#}") })),
        ),
    }
}

#[derive(Deserialize)]
struct McpAppResourceQuery {
    server_key: String,
    uri: String,
}

async fn get_mcp_apps_resource(
    State(state): State<AppState>,
    Query(q): Query<McpAppResourceQuery>,
) -> impl IntoResponse {
    let rootfs = state.rootfs.lock().await.clone();
    let ws = state.workspace.lock().await.clone();
    match state
        .mcp_apps
        .read_resource(&rootfs, &ws, &q.server_key, &q.uri)
        .await
    {
        Ok(v) => (StatusCode::OK, Json(v)),
        Err(e) => (
            StatusCode::INTERNAL_SERVER_ERROR,
            Json(json!({ "error": format!("{e:#}") })),
        ),
    }
}

#[derive(Deserialize)]
struct McpAppRpcReq {
    server_key: String,
    method: String,
    #[serde(default)]
    params: Value,
}

async fn post_mcp_apps_rpc(
    State(state): State<AppState>,
    Json(req): Json<McpAppRpcReq>,
) -> impl IntoResponse {
    let rootfs = state.rootfs.lock().await.clone();
    let ws = state.workspace.lock().await.clone();
    match state
        .mcp_apps
        .proxy_rpc(&rootfs, &ws, &req.server_key, &req.method, req.params)
        .await
    {
        Ok(result) => (StatusCode::OK, Json(json!({ "ok": true, "result": result }))),
        Err(e) => (
            StatusCode::INTERNAL_SERVER_ERROR,
            Json(json!({ "ok": false, "error": format!("{e:#}") })),
        ),
    }
}

#[derive(Deserialize)]
struct McpAppRestartReq {
    server_key: String,
}

async fn post_mcp_apps_restart(
    State(state): State<AppState>,
    Json(req): Json<McpAppRestartReq>,
) -> impl IntoResponse {
    state.mcp_apps.restart_server(&req.server_key).await;
    (StatusCode::OK, Json(json!({ "ok": true })))
}

#[derive(Deserialize)]
struct RegisterOpaqueFileReq {
    path: String,
}

async fn post_mcp_apps_register_file(
    State(state): State<AppState>,
    Json(req): Json<RegisterOpaqueFileReq>,
) -> impl IntoResponse {
    let uri = state.mcp_apps.register_opaque_file(&req.path).await;
    (StatusCode::OK, Json(json!({ "ok": true, "resource_uri": uri })))
}

// --- Workspace & Side Panel Utilities Handlers ---

#[derive(Deserialize)]
struct FilesQuery {
    dir: Option<String>,
    query: Option<String>,
}

async fn get_workspace_files(
    State(state): State<AppState>,
    Query(q): Query<FilesQuery>,
) -> impl IntoResponse {
    let rootfs = state.rootfs.lock().await.clone();
    let dir = match q.dir.filter(|s| !s.trim().is_empty()) {
        Some(d) => d,
        None => state.workspace.lock().await.clone(),
    };
    let query = q.query.unwrap_or_default();
    match list_files(&rootfs, &dir, &query).await {
        Ok(entries) => (StatusCode::OK, Json(json!({ "dir": dir, "entries": entries }))),
        Err(e) => (
            StatusCode::INTERNAL_SERVER_ERROR,
            Json(json!({ "dir": dir, "entries": [], "error": format!("{e:#}") })),
        ),
    }
}

#[derive(Deserialize)]
struct FileReadQuery {
    path: String,
}

async fn get_workspace_file(
    State(state): State<AppState>,
    Query(q): Query<FileReadQuery>,
) -> impl IntoResponse {
    let rootfs = state.rootfs.lock().await.clone();
    match read_file(&rootfs, &q.path).await {
        Ok(v) => (StatusCode::OK, Json(v)),
        Err(e) => (
            StatusCode::INTERNAL_SERVER_ERROR,
            Json(json!({ "error": format!("{e:#}") })),
        ),
    }
}

#[derive(Deserialize)]
struct FileWriteReq {
    path: String,
    content: String,
    #[serde(default)]
    is_base64: bool,
}

async fn post_workspace_file(
    State(state): State<AppState>,
    Json(req): Json<FileWriteReq>,
) -> impl IntoResponse {
    let rootfs = state.rootfs.lock().await.clone();
    match write_file(&rootfs, &req.path, &req.content, req.is_base64).await {
        Ok(()) => (StatusCode::OK, Json(json!({ "ok": true }))),
        Err(e) => (
            StatusCode::INTERNAL_SERVER_ERROR,
            Json(json!({ "ok": false, "error": format!("{e:#}") })),
        ),
    }
}

async fn get_workspace_git_review(
    State(state): State<AppState>,
    Query(q): Query<WorkspaceQuery>,
) -> impl IntoResponse {
    let rootfs = state.rootfs.lock().await.clone();
    let ws = match q.workspace.filter(|s| !s.trim().is_empty()) {
        Some(w) => w,
        None => state.workspace.lock().await.clone(),
    };
    match git_review(&rootfs, &ws).await {
        Ok(summary) => (StatusCode::OK, Json(json!(summary))),
        Err(e) => (
            StatusCode::OK,
            Json(json!({
                "is_git_repo": false,
                "branch": "",
                "total_added": 0,
                "total_deleted": 0,
                "files": [],
                "error": format!("{e:#}"),
            })),
        ),
    }
}

#[derive(Deserialize)]
struct ArtifactsQuery {
    session_id: Option<String>,
}

async fn get_workspace_artifacts(
    State(state): State<AppState>,
    Query(q): Query<ArtifactsQuery>,
) -> impl IntoResponse {
    let rootfs = state.rootfs.lock().await.clone();
    let sid = match q.session_id.filter(|s| !s.trim().is_empty()) {
        Some(s) => s,
        None => {
            let guard = state.session.lock().await;
            if let Some(sess) = guard.as_ref() {
                sess.meta.lock().await.session_id.clone()
            } else {
                String::new()
            }
        }
    };
    match list_artifacts(&rootfs, &sid).await {
        Ok(items) => (StatusCode::OK, Json(json!({ "artifacts": items }))),
        Err(e) => (
            StatusCode::OK,
            Json(json!({ "artifacts": [], "error": format!("{e:#}") })),
        ),
    }
}

async fn get_workspace_projects(State(state): State<AppState>) -> impl IntoResponse {
    let rootfs = state.rootfs.lock().await.clone();
    let ws = state.workspace.lock().await.clone();
    match list_projects(&rootfs, &ws).await {
        Ok(projects) => (StatusCode::OK, Json(json!({ "projects": projects }))),
        Err(e) => (
            StatusCode::OK,
            Json(json!({ "projects": [], "error": format!("{e:#}") })),
        ),
    }
}

#[derive(Deserialize)]
struct TerminalRunReq {
    cwd: Option<String>,
    cmd: String,
}

async fn post_terminal_run(
    State(state): State<AppState>,
    Json(req): Json<TerminalRunReq>,
) -> impl IntoResponse {
    let rootfs = state.rootfs.lock().await.clone();
    let cwd = match req.cwd.filter(|s| !s.trim().is_empty()) {
        Some(c) => c,
        None => state.workspace.lock().await.clone(),
    };
    match run_terminal(&rootfs, &cwd, &req.cmd).await {
        Ok(res) => (StatusCode::OK, Json(res)),
        Err(e) => (
            StatusCode::INTERNAL_SERVER_ERROR,
            Json(json!({ "ok": false, "exit_code": -1, "output": format!("{e:#}") })),
        ),
    }
}

// --- Orchestrator Settings (~/.gemini/antigravity-cli/settings.json) ---

#[derive(Deserialize, Serialize, Clone)]
struct OrchestratorSlot {
    model: String,
    effort: String,
}

#[derive(Deserialize, Serialize, Clone)]
struct OrchestratorReq {
    planner: OrchestratorSlot,
    executor: OrchestratorSlot,
}

fn orchestrator_settings_path(rootfs: &str) -> String {
    let base = rootfs.trim_end_matches('/');
    format!("{base}/root/.gemini/antigravity-cli/settings.json")
}

async fn read_settings_raw(path: &str) -> Option<String> {
    let escaped = path.replace('\'', "'\\''");
    if let Ok((true, out)) = run_su(&format!("if [ -f '{escaped}' ]; then cat '{escaped}'; fi")).await {
        let trimmed = out.trim();
        if !trimmed.is_empty() {
            return Some(out);
        }
        return None;
    }
    std::fs::read_to_string(path).ok()
}

async fn read_orchestrator_json(rootfs: &str) -> Value {
    let path = orchestrator_settings_path(rootfs);
    let mut planner_model = "gemini-4-neon".to_string();
    let mut planner_effort = "high".to_string();
    let mut executor_model = "gemini-4-hydrogen".to_string();
    let mut executor_effort = "medium".to_string();

    if let Some(raw) = read_settings_raw(&path).await {
        if let Ok(v) = serde_json::from_str::<Value>(&raw) {
            if let Some(orch) = v.get("orchestrator") {
                if let Some(p) = orch.get("planner") {
                    if let Some(m) = p.get("model").and_then(|x| x.as_str()) {
                        if !m.trim().is_empty() {
                            planner_model = m.trim().to_string();
                        }
                    }
                    if let Some(e) = p.get("effort").and_then(|x| x.as_str()) {
                        if !e.trim().is_empty() {
                            planner_effort = e.trim().to_string();
                        }
                    }
                }
                if let Some(ex) = orch.get("executor") {
                    if let Some(m) = ex.get("model").and_then(|x| x.as_str()) {
                        if !m.trim().is_empty() {
                            executor_model = m.trim().to_string();
                        }
                    }
                    if let Some(e) = ex.get("effort").and_then(|x| x.as_str()) {
                        if !e.trim().is_empty() {
                            executor_effort = e.trim().to_string();
                        }
                    }
                }
            }
        }
    }

    json!({
        "ok": true,
        "planner": { "model": planner_model, "effort": planner_effort },
        "executor": { "model": executor_model, "effort": executor_effort },
        "path": path,
    })
}

async fn get_orchestrator(State(state): State<AppState>) -> impl IntoResponse {
    let rootfs = state.rootfs.lock().await.clone();
    (StatusCode::OK, Json(read_orchestrator_json(&rootfs).await))
}

async fn post_orchestrator(
    State(state): State<AppState>,
    Json(req): Json<OrchestratorReq>,
) -> impl IntoResponse {
    let rootfs = state.rootfs.lock().await.clone();
    let path = orchestrator_settings_path(&rootfs);
    let parent = match path.rsplit_once('/') {
        Some((dir, _)) => dir.to_string(),
        None => "/".to_string(),
    };

    let mut root_val = read_settings_raw(&path)
        .await
        .and_then(|raw| serde_json::from_str::<Value>(&raw).ok())
        .filter(|v| v.is_object())
        .unwrap_or_else(|| json!({}));

    if let Some(obj) = root_val.as_object_mut() {
        obj.insert(
            "orchestrator".to_string(),
            json!({
                "planner": {
                    "model": req.planner.model.trim(),
                    "effort": req.planner.effort.trim(),
                },
                "executor": {
                    "model": req.executor.model.trim(),
                    "effort": req.executor.effort.trim(),
                },
            }),
        );
    }

    let serialized = match serde_json::to_string_pretty(&root_val) {
        Ok(s) => s,
        Err(e) => {
            return (
                StatusCode::INTERNAL_SERVER_ERROR,
                Json(json!({ "ok": false, "error": format!("序列化配置失败: {e}") })),
            );
        }
    };

    let esc_parent = parent.replace('\'', "'\\''");
    let esc_path = path.replace('\'', "'\\''");
    let cmd = format!(
        "mkdir -p '{esc_parent}' && cat <<'__AGY_SETTINGS_EOF__' > '{esc_path}'\n{serialized}\n__AGY_SETTINGS_EOF__\nchmod 600 '{esc_path}'"
    );
    match run_su(&cmd).await {
        Ok((true, _)) => (StatusCode::OK, Json(read_orchestrator_json(&rootfs).await)),
        Ok((false, out)) => (
            StatusCode::INTERNAL_SERVER_ERROR,
            Json(json!({ "ok": false, "error": format!("写入 settings.json 失败: {}", out.trim()) })),
        ),
        Err(e) => (
            StatusCode::INTERNAL_SERVER_ERROR,
            Json(json!({ "ok": false, "error": format!("执行 su 写入失败: {e}") })),
        ),
    }
}
