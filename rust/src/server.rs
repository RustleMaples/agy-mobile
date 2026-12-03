use crate::acp::AcpSession;
use crate::chroot::{
    bootstrap_rootfs, chroot_shell_cmd, ensure_mounted, exec_in_chroot_stream,
    invalidate_mount_cache, probe_status, run_su, DEFAULT_ROOTFS, DEFAULT_WORKSPACE,
};
use crate::types::{AttachmentInput, CoreEvent, QuotaItem};
use axum::extract::ws::{Message, WebSocket, WebSocketUpgrade};
use axum::extract::{DefaultBodyLimit, State};
use axum::http::StatusCode;
use axum::response::IntoResponse;
use axum::routing::{get, post};
use axum::{Json, Router};
use futures_util::{SinkExt, StreamExt};
use serde::Deserialize;
use serde_json::{json, Value};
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
    pub session: Arc<Mutex<Option<Arc<AcpSession>>>>,
    pub login_stdin: Arc<Mutex<Option<ChildStdin>>>,
    pub events: broadcast::Sender<CoreEvent>,
}

impl AppState {
    pub fn new() -> Self {
        let (events, _) = broadcast::channel(4096);
        Self {
            rootfs: Arc::new(Mutex::new(DEFAULT_ROOTFS.to_string())),
            workspace: Arc::new(Mutex::new(DEFAULT_WORKSPACE.to_string())),
            session: Arc::new(Mutex::new(None)),
            login_stdin: Arc::new(Mutex::new(None)),
            events,
        }
    }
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
        .route("/api/session/prompt", post(post_session_prompt))
        .route("/api/session/permission", post(post_session_permission))
        .route("/api/session/cancel", post(post_session_cancel))
        .route("/ws", get(ws_handler))
        .layer(DefaultBodyLimit::max(64 * 1024 * 1024))
        .layer(CorsLayer::permissive())
        .with_state(state)
}

async fn get_status(State(state): State<AppState>) -> impl IntoResponse {
    let rootfs = state.rootfs.lock().await.clone();
    let workspace = state.workspace.lock().await.clone();
    let session_id = state
        .session
        .lock()
        .await
        .as_ref()
        .map(|s| s.session_id.clone());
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
    let rootfs = state.rootfs.lock().await.clone();
    if let Some(ws) = req.workspace.filter(|s| !s.trim().is_empty()) {
        *state.workspace.lock().await = ws;
    }
    let workspace = state.workspace.lock().await.clone();
    let skip_perms = req.skip_permissions.unwrap_or(false);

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
    let sess = state.session.lock().await.clone();
    let Some(sess) = sess else {
        return (StatusCode::OK, Json(json!({ "sessions": [] })));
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
    let sess = state.session.lock().await.clone();
    let Some(sess) = sess else {
        return (
            StatusCode::BAD_REQUEST,
            Json(json!({"error": "No active ACP process. Start session first."})),
        );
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
    let sess = state.session.lock().await.clone();
    let Some(sess) = sess else {
        return (
            StatusCode::BAD_REQUEST,
            Json(json!({"error": "No active ACP process. Start session first."})),
        );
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
    let sess = state.session.lock().await.clone();
    match sess {
        Some(s) => (StatusCode::OK, Json(json!({ "meta": s.get_meta().await }))),
        None => (StatusCode::NOT_FOUND, Json(json!({ "error": "No active session" }))),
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
    let sess = state.session.lock().await.clone();
    let Some(sess) = sess else {
        return (StatusCode::BAD_REQUEST, Json(json!({"error": "No active session"})));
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
    let sess = state.session.lock().await.clone();
    let Some(sess) = sess else {
        return (StatusCode::BAD_REQUEST, Json(json!({"error": "No active session"})));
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
    let sess = state.session.lock().await.clone();
    let Some(sess) = sess else {
        return (
            StatusCode::BAD_REQUEST,
            Json(json!({"error": "No active ACP session. Start a session first."})),
        );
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
