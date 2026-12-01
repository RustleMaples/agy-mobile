use crate::acp::AcpSession;
use crate::chroot::{
    bootstrap_rootfs, chroot_shell_cmd, ensure_mounted, exec_in_chroot_stream, probe_status,
    run_su, DEFAULT_ROOTFS, DEFAULT_WORKSPACE,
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
    let cmd = chroot_shell_cmd(&rootfs, "agy -p /usage 2>/dev/null");
    let (ok, out) = match run_su(&cmd).await {
        Ok(res) => res,
        Err(e) => {
            return (
                StatusCode::INTERNAL_SERVER_ERROR,
                Json(json!({ "error": format!("{e:#}"), "items": [] })),
            );
        }
    };
    let mut items = Vec::new();
    for line in out.lines() {
        let parts: Vec<&str> = line.split('\t').collect();
        if parts.len() >= 3 {
            let group = parts[0].trim().to_string();
            let limit_name = parts[1].trim().to_string();
            let remaining = parts[2].trim().to_string();
            let reset_at = parts.get(3).map(|s| s.trim().to_string()).unwrap_or_default();
            let percent = remaining
                .strip_suffix('%')
                .and_then(|s| s.trim().parse::<f64>().ok())
                .map(|v| (v / 100.0).clamp(0.0, 1.0));
            items.push(QuotaItem {
                group,
                limit_name,
                remaining,
                percent,
                reset_at,
            });
        }
    }
    (
        StatusCode::OK,
        Json(json!({ "ok": ok, "items": items, "raw": out })),
    )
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
        Ok(meta) => (StatusCode::OK, Json(json!({ "meta": meta }))),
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
