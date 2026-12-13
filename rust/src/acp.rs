use crate::chroot::{chroot_shell_cmd, ensure_mounted};
use crate::types::{
    AttachmentInput, CoreEvent, ModeInfo, ModelInfo, PermissionOption, PlanStep, ReplayImage,
    ReplayMessage, ReplayToolCall, SessionLoadSnapshot, SessionMeta, SessionSummary,
};
use anyhow::{anyhow, bail, Context, Result};
use serde_json::{json, Value};
use std::collections::HashMap;
use std::process::Stdio;
use std::sync::atomic::{AtomicBool, AtomicU64, Ordering};
use std::sync::Arc;
use std::time::{Duration, Instant};
use tokio::io::{AsyncBufReadExt, AsyncWriteExt, BufReader};
use tokio::process::{Child, ChildStdin, Command};
use tokio::sync::{broadcast, oneshot, Mutex};
use tracing::{error, info, warn};

#[derive(Default)]
struct TurnMetricsTracker {
    turn_started_at: Option<Instant>,
    in_burst: bool,
    burst_start: Option<Instant>,
    burst_last_chunk: Option<Instant>,
    accumulated_decode_ms: u64,
    in_tool: bool,
    tool_started_at: Option<Instant>,
    accumulated_tool_ms: u64,
}

impl TurnMetricsTracker {
    fn start_turn(&mut self) {
        self.turn_started_at = Some(Instant::now());
        self.in_burst = false;
        self.burst_start = None;
        self.burst_last_chunk = None;
        self.accumulated_decode_ms = 0;
        self.in_tool = false;
        self.tool_started_at = None;
        self.accumulated_tool_ms = 0;
    }

    fn close_burst(&mut self) {
        if self.in_burst {
            if let Some(start) = self.burst_start {
                let end = self.burst_last_chunk.unwrap_or_else(Instant::now);
                let ms = end.saturating_duration_since(start).as_millis() as u64;
                self.accumulated_decode_ms += ms.max(150);
            }
            self.in_burst = false;
            self.burst_start = None;
            self.burst_last_chunk = None;
        }
    }

    fn close_tool(&mut self) {
        if self.in_tool {
            if let Some(start) = self.tool_started_at {
                let ms = Instant::now().saturating_duration_since(start).as_millis() as u64;
                self.accumulated_tool_ms += ms;
            }
            self.in_tool = false;
            self.tool_started_at = None;
        }
    }

    fn on_model_chunk(&mut self) {
        let now = Instant::now();
        self.close_tool();
        if !self.in_burst {
            self.in_burst = true;
            self.burst_start = Some(now);
        }
        self.burst_last_chunk = Some(now);
    }

    fn on_tool_event(&mut self, status: &str) {
        self.close_burst();
        let lower = status.trim().to_ascii_lowercase();
        let is_done = matches!(
            lower.as_str(),
            "completed" | "done" | "success" | "failed" | "error" | "cancelled"
        );
        if is_done {
            self.close_tool();
        } else if !self.in_tool {
            self.in_tool = true;
            self.tool_started_at = Some(Instant::now());
        }
    }

    fn finish_turn(&mut self) -> u64 {
        let Some(turn_start) = self.turn_started_at else {
            return 0;
        };
        self.close_burst();
        self.close_tool();
        if self.accumulated_decode_ms >= 200 {
            self.accumulated_decode_ms
        } else {
            let total_ms = Instant::now()
                .saturating_duration_since(turn_start)
                .as_millis() as u64;
            total_ms.saturating_sub(self.accumulated_tool_ms).max(200)
        }
    }
}

pub struct AcpSession {
    child: Mutex<Child>,
    stdin: Mutex<ChildStdin>,
    next_id: AtomicU64,
    pending: Arc<Mutex<HashMap<u64, oneshot::Sender<Result<Value>>>>>,
    replay: Arc<std::sync::Mutex<Option<ReplayAccumulator>>>,
    active_sid: Arc<std::sync::Mutex<String>>,
    metrics: Arc<std::sync::Mutex<TurnMetricsTracker>>,
    alive: Arc<AtomicBool>,
    pub rootfs: String,
    pub session_id: String,
    pub workspace: String,
    pub meta: Mutex<SessionMeta>,
}

impl AcpSession {
    pub async fn start(
        rootfs: &str,
        workspace: &str,
        skip_permissions: bool,
        tx: broadcast::Sender<CoreEvent>,
    ) -> Result<Arc<Self>> {
        ensure_mounted(rootfs).await?;

        let mut agy_cmd = String::from("agy acp --stdio");
        if skip_permissions {
            agy_cmd.push_str(" --dangerously-skip-permissions");
        }
        let wrapped = chroot_shell_cmd(rootfs, &agy_cmd);

        let mut child = Command::new("su")
            .args(["-M", "-c", &wrapped])
            .stdin(Stdio::piped())
            .stdout(Stdio::piped())
            .stderr(Stdio::piped())
            .kill_on_drop(true)
            .spawn()
            .context("failed to spawn agy acp inside chroot")?;

        let stdin = child.stdin.take().context("missing child stdin")?;
        let stdout = child.stdout.take().context("missing child stdout")?;
        let stderr = child.stderr.take().context("missing child stderr")?;

        let pending: Arc<Mutex<HashMap<u64, oneshot::Sender<Result<Value>>>>> =
            Arc::new(Mutex::new(HashMap::new()));
        let replay: Arc<std::sync::Mutex<Option<ReplayAccumulator>>> =
            Arc::new(std::sync::Mutex::new(None));
        let active_sid: Arc<std::sync::Mutex<String>> =
            Arc::new(std::sync::Mutex::new(String::new()));
        let metrics: Arc<std::sync::Mutex<TurnMetricsTracker>> =
            Arc::new(std::sync::Mutex::new(TurnMetricsTracker::default()));
        let alive = Arc::new(AtomicBool::new(true));

        let tx_err = tx.clone();
        tokio::spawn(async move {
            let mut lines = BufReader::new(stderr).lines();
            while let Ok(Some(line)) = lines.next_line().await {
                let _ = tx_err.send(CoreEvent::SetupLog {
                    line: format!("[agy-acp] {line}"),
                });
            }
        });

        let pending_reader = Arc::clone(&pending);
        let replay_reader = Arc::clone(&replay);
        let active_sid_reader = Arc::clone(&active_sid);
        let metrics_reader = Arc::clone(&metrics);
        let alive_reader = Arc::clone(&alive);
        let rootfs_reader = rootfs.to_string();
        let tx_reader = tx.clone();
        tokio::spawn(async move {
            let mut lines = BufReader::new(stdout).lines();
            while let Ok(Some(line)) = lines.next_line().await {
                let trimmed = line.trim();
                if trimmed.is_empty() {
                    continue;
                }
                let msg: Value = match serde_json::from_str(trimmed) {
                    Ok(v) => v,
                    Err(e) => {
                        warn!("non-JSON line from agy acp: {trimmed} ({e})");
                        continue;
                    }
                };

                if msg.get("method").is_none() && msg.get("id").is_some() {
                    if let Some(id) = msg.get("id").and_then(|v| v.as_u64()) {
                        let waiter = pending_reader.lock().await.remove(&id);
                        if let Some(ch) = waiter {
                            if let Some(err) = msg.get("error") {
                                let _ = ch.send(Err(anyhow!("ACP RPC error: {err}")));
                            } else {
                                let _ = ch.send(Ok(msg.get("result").cloned().unwrap_or(Value::Null)));
                            }
                        }
                    }
                    continue;
                }

                if let Some(method) = msg.get("method").and_then(|v| v.as_str()) {
                    let params = msg.get("params").cloned().unwrap_or(Value::Null);
                    match method {
                        "session/update" => {
                            let handled_in_replay = if let Ok(mut guard) = replay_reader.lock() {
                                if let Some(acc) = guard.as_mut() {
                                    apply_replay_update(acc, &params);
                                    true
                                } else {
                                    false
                                }
                            } else {
                                false
                            };
                            if !handled_in_replay {
                                let update = params.get("update").unwrap_or(&params);
                                let kind = update
                                    .get("sessionUpdate")
                                    .and_then(|v| v.as_str())
                                    .unwrap_or("");
                                match kind {
                                    "agent_message_chunk" | "agent_thought_chunk" => {
                                        if let Ok(mut m) = metrics_reader.lock() {
                                            m.on_model_chunk();
                                        }
                                    }
                                    "tool_call" | "tool_call_update" => {
                                        let status = update
                                            .get("status")
                                            .and_then(|v| v.as_str())
                                            .unwrap_or("in_progress");
                                        if let Ok(mut m) = metrics_reader.lock() {
                                            m.on_tool_event(status);
                                        }
                                    }
                                    _ => {}
                                }
                                handle_session_update(
                                    &params,
                                    &tx_reader,
                                    &rootfs_reader,
                                    &active_sid_reader,
                                );
                            }
                        }
                        "session/request_permission" => {
                            let rpc_id = msg.get("id").cloned().unwrap_or(Value::Null);
                            handle_permission_request(rpc_id, &params, &tx_reader);
                        }
                        other => info!("unhandled ACP method: {other}"),
                    }
                }
            }
            alive_reader.store(false, Ordering::Release);
            for (_, ch) in pending_reader.lock().await.drain() {
                let _ = ch.send(Err(anyhow!("agy acp process exited")));
            }
            let _ = tx_reader.send(CoreEvent::Error {
                message: "agy acp process exited".to_string(),
            });
        });

        let empty_meta = SessionMeta {
            session_id: String::new(),
            workspace: workspace.to_string(),
            tier_name: String::new(),
            current_model: String::new(),
            models: Vec::new(),
            current_mode: "default".to_string(),
            modes: Vec::new(),
        };

        let temp = Arc::new(Self {
            child: Mutex::new(child),
            stdin: Mutex::new(stdin),
            next_id: AtomicU64::new(1),
            pending,
            replay,
            active_sid,
            metrics,
            alive,
            rootfs: rootfs.to_string(),
            session_id: String::new(),
            workspace: workspace.to_string(),
            meta: Mutex::new(empty_meta),
        });

        let _init_res = temp
            .request(
                "initialize",
                json!({
                    "protocolVersion": 1,
                    "clientInfo": { "name": "agy-mobile", "version": "0.2.0" },
                    "clientCapabilities": {
                        "fs": { "readTextFile": false, "writeTextFile": false }
                    }
                }),
            )
            .await
            .context("ACP initialize failed")?;

        let sess_res = temp
            .request(
                "session/new",
                json!({
                    "cwd": workspace,
                    "mcpServers": []
                }),
            )
            .await
            .context("ACP session/new failed")?;

        let meta = parse_session_meta(&sess_res, workspace);
        let session_id = meta.session_id.clone();

        let mut inner = Arc::try_unwrap(temp).map_err(|_| anyhow!("arc unwrap failed"))?;
        inner.session_id = session_id.clone();
        if let Ok(mut g) = inner.active_sid.lock() {
            *g = session_id;
        }
        inner.meta = Mutex::new(meta.clone());
        let session = Arc::new(inner);

        let _ = tx.send(CoreEvent::SessionStarted { meta });
        Ok(session)
    }

    pub async fn set_model(&self, model_id: &str) -> Result<SessionMeta> {
        let sid = self.meta.lock().await.session_id.clone();
        let _ = self
            .request(
                "session/set_model",
                json!({
                    "sessionId": sid,
                    "modelId": model_id
                }),
            )
            .await?;
        let mut m = self.meta.lock().await;
        m.current_model = model_id.to_string();
        Ok(m.clone())
    }

    pub async fn set_mode(&self, mode_id: &str) -> Result<SessionMeta> {
        let sid = self.meta.lock().await.session_id.clone();
        let _ = self
            .request(
                "session/set_mode",
                json!({
                    "sessionId": sid,
                    "modeId": mode_id
                }),
            )
            .await?;
        let mut m = self.meta.lock().await;
        m.current_mode = mode_id.to_string();
        Ok(m.clone())
    }

    pub async fn list_sessions(&self) -> Result<Vec<SessionSummary>> {
        let res = self.request("session/list", json!({})).await?;
        let sessions = res
            .get("sessions")
            .and_then(|v| v.as_array())
            .map(|arr| {
                arr.iter()
                    .map(|s| SessionSummary {
                        session_id: s
                            .get("sessionId")
                            .and_then(|x| x.as_str())
                            .unwrap_or("")
                            .to_string(),
                        title: s
                            .get("title")
                            .and_then(|x| x.as_str())
                            .unwrap_or("Untitled")
                            .to_string(),
                        cwd: s
                            .get("cwd")
                            .and_then(|x| x.as_str())
                            .unwrap_or("")
                            .to_string(),
                        updated_at: s
                            .get("updatedAt")
                            .and_then(|x| x.as_str())
                            .unwrap_or("")
                            .to_string(),
                    })
                    .filter(|s| !s.session_id.is_empty())
                    .collect()
            })
            .unwrap_or_default();
        Ok(sessions)
    }

    pub async fn new_session(
        &self,
        workspace: &str,
        tx: &broadcast::Sender<CoreEvent>,
    ) -> Result<SessionMeta> {
        let sess_res = self
            .request(
                "session/new",
                json!({
                    "cwd": workspace,
                    "mcpServers": []
                }),
            )
            .await?;
        let meta = parse_session_meta(&sess_res, workspace);
        if let Ok(mut g) = self.active_sid.lock() {
            *g = meta.session_id.clone();
        }
        *self.meta.lock().await = meta.clone();
        let _ = tx.send(CoreEvent::SessionStarted { meta: meta.clone() });
        Ok(meta)
    }

    pub async fn load_session(
        &self,
        session_id: &str,
        cwd: &str,
        tx: &broadcast::Sender<CoreEvent>,
    ) -> Result<SessionLoadSnapshot> {
        const MAX_HISTORY_MESSAGES: usize = 40;

        {
            if let Ok(mut guard) = self.replay.lock() {
                *guard = Some(ReplayAccumulator::default());
            }
        }

        let rpc_res = self
            .request(
                "session/load",
                json!({
                    "sessionId": session_id,
                    "cwd": cwd,
                    "mcpServers": []
                }),
            )
            .await;

        let acc = self
            .replay
            .lock()
            .ok()
            .and_then(|mut guard| guard.take())
            .unwrap_or_default();

        let res = rpc_res?;
        let mut meta = parse_session_meta(&res, cwd);
        if meta.session_id == "default" || meta.session_id.is_empty() {
            meta.session_id = session_id.to_string();
        }
        // Preserve model/mode lists if session/load omits them
        {
            let prev = self.meta.lock().await;
            if meta.models.is_empty() {
                meta.models = prev.models.clone();
            }
            if meta.current_model.is_empty() {
                meta.current_model = prev.current_model.clone();
            }
            if meta.modes.is_empty() {
                meta.modes = prev.modes.clone();
            }
            if meta.tier_name.is_empty() {
                meta.tier_name = prev.tier_name.clone();
            }
        }
        *self.meta.lock().await = meta.clone();
        if let Ok(mut g) = self.active_sid.lock() {
            *g = meta.session_id.clone();
        }
        let _ = tx.send(CoreEvent::SessionStarted { meta: meta.clone() });

        let total_messages = acc.messages.len();
        let messages = if total_messages > MAX_HISTORY_MESSAGES {
            acc.messages[total_messages - MAX_HISTORY_MESSAGES..].to_vec()
        } else {
            acc.messages
        };

        let transcript_stats = read_transcript_tail_stats(&self.rootfs, &meta.session_id, None).await;
        let (cache_hit_rate, cache_read_tokens, input_tokens, output_tokens) =
            match transcript_stats {
                Some(s) if s.matched_steps > 0 => (
                    compute_cache_hit_rate(s.input_tokens, s.cache_read_tokens),
                    Some(s.cache_read_tokens),
                    Some(s.input_tokens),
                    Some(s.output_tokens),
                ),
                _ => (None, None, None, None),
            };

        Ok(SessionLoadSnapshot {
            meta,
            messages,
            total_messages,
            plan: acc.plan,
            usage_used: acc.usage_used,
            usage_size: acc.usage_size,
            cache_hit_rate,
            cache_read_tokens,
            input_tokens,
            output_tokens,
        })
    }

    pub async fn get_meta(&self) -> SessionMeta {
        self.meta.lock().await.clone()
    }

    pub async fn request(&self, method: &str, params: Value) -> Result<Value> {
        let id = self.next_id.fetch_add(1, Ordering::SeqCst);
        let (tx, rx) = oneshot::channel();
        self.pending.lock().await.insert(id, tx);

        let payload = json!({
            "jsonrpc": "2.0",
            "id": id,
            "method": method,
            "params": params
        });
        self.write_json(&payload).await?;

        rx.await.context("ACP response channel closed")?
    }

    pub async fn notify(&self, method: &str, params: Value) -> Result<()> {
        let payload = json!({
            "jsonrpc": "2.0",
            "method": method,
            "params": params
        });
        self.write_json(&payload).await
    }

    pub async fn respond_permission(&self, rpc_id: Value, option_id: Option<String>) -> Result<()> {
        let outcome = match option_id {
            Some(opt) => json!({ "outcome": "selected", "optionId": opt }),
            None => json!({ "outcome": "cancelled" }),
        };
        let payload = json!({
            "jsonrpc": "2.0",
            "id": rpc_id,
            "result": { "outcome": outcome }
        });
        self.write_json(&payload).await
    }

    pub async fn prompt(
        &self,
        text: &str,
        attachments: Vec<AttachmentInput>,
        tx: broadcast::Sender<CoreEvent>,
    ) -> Result<()> {
        let sid = self.meta.lock().await.session_id.clone();
        let mut blocks: Vec<Value> = Vec::new();
        for att in attachments {
            if att.is_image {
                blocks.push(json!({
                    "type": "image",
                    "data": att.base64_data,
                    "mimeType": att.mime_type
                }));
            } else if att.is_binary {
                let safe_name: String = att
                    .name
                    .chars()
                    .map(|c| {
                        if c.is_ascii_alphanumeric() || c == '.' || c == '-' || c == '_' {
                            c
                        } else {
                            '_'
                        }
                    })
                    .collect();
                let safe_name = if safe_name.is_empty() {
                    format!(
                        "attachment_{}.bin",
                        std::time::SystemTime::now()
                            .duration_since(std::time::UNIX_EPOCH)
                            .map(|d| d.as_secs())
                            .unwrap_or(0)
                    )
                } else {
                    safe_name
                };
                match save_binary_attachment(
                    &self.rootfs,
                    &safe_name,
                    att.source_path.as_deref(),
                    &att.base64_data,
                )
                .await
                {
                    Ok(chroot_path) => {
                        blocks.push(json!({
                            "type": "text",
                            "text": format!("[Attached binary file: {} ({}) saved at: {} — use read_file to inspect it]", att.name, att.mime_type, chroot_path)
                        }));
                    }
                    Err(e) => {
                        warn!("binary attachment save failed for {}: {e:#}", att.name);
                        blocks.push(json!({
                            "type": "text",
                            "text": format!("[Attached binary file: {} ({}), failed to save to disk: {e}]", att.name, att.mime_type)
                        }));
                    }
                }
            } else {
                blocks.push(json!({
                    "type": "text",
                    "text": format!("[Attached file: {} ({})]\n{}\n[End attached file]", att.name, att.mime_type, att.base64_data)
                }));
            }
        }
        if !text.is_empty() {
            blocks.push(json!({ "type": "text", "text": text }));
        }
        let baseline_step = read_transcript_tail_stats(&self.rootfs, &sid, None)
            .await
            .map(|s| s.last_step_index)
            .unwrap_or(0);
        if let Ok(mut m) = self.metrics.lock() {
            m.start_turn();
        }
        let res = self
            .request(
                "session/prompt",
                json!({
                    "sessionId": sid,
                    "prompt": blocks
                }),
            )
            .await;

        match res {
            Ok(v) => {
                let stop_reason = v
                    .get("stopReason")
                    .and_then(|s| s.as_str())
                    .unwrap_or("end_turn")
                    .to_string();
                let generation_ms = self.metrics.lock().ok().map(|mut m| m.finish_turn()).unwrap_or(0);

                let mut t_stats =
                    read_transcript_tail_stats(&self.rootfs, &sid, Some(baseline_step)).await;
                if t_stats.as_ref().map(|s| s.matched_steps).unwrap_or(0) == 0 {
                    tokio::time::sleep(Duration::from_millis(80)).await;
                    t_stats =
                        read_transcript_tail_stats(&self.rootfs, &sid, Some(baseline_step)).await;
                }

                let (input_tokens, cache_read_tokens, output_tokens) = match t_stats {
                    Some(s) if s.matched_steps > 0 => (
                        Some(s.input_tokens),
                        Some(s.cache_read_tokens),
                        Some(s.output_tokens),
                    ),
                    _ => match parse_acp_usage(&v) {
                        Some((inp, cr, out)) => (Some(inp), Some(cr), Some(out)),
                        None => (None, None, None),
                    },
                };

                let cache_hit_rate = match (input_tokens, cache_read_tokens) {
                    (Some(inp), Some(cr)) => compute_cache_hit_rate(inp, cr),
                    _ => None,
                };
                let output_tok_per_sec = match output_tokens {
                    Some(out) if out > 0 && generation_ms > 0 => {
                        let secs = (generation_ms as f64 / 1000.0).max(0.2);
                        Some(out as f64 / secs)
                    }
                    _ => None,
                };

                let _ = tx.send(CoreEvent::TurnComplete {
                    stop_reason,
                    output_tokens,
                    input_tokens,
                    cache_read_tokens,
                    cache_hit_rate,
                    output_tok_per_sec,
                    generation_ms: if generation_ms > 0 {
                        Some(generation_ms)
                    } else {
                        None
                    },
                });
                Ok(())
            }
            Err(e) => {
                error!("session/prompt failed: {e:#}");
                let _ = tx.send(CoreEvent::Error {
                    message: format!("Prompt failed: {e:#}"),
                });
                Err(e)
            }
        }
    }

    pub async fn cancel(&self) -> Result<()> {
        let sid = self.meta.lock().await.session_id.clone();
        self.notify("session/cancel", json!({ "sessionId": sid }))
            .await
    }

    pub fn is_alive(&self) -> bool {
        self.alive.load(Ordering::Acquire)
    }

    pub async fn stop(&self) {
        self.alive.store(false, Ordering::Release);
        let mut child = self.child.lock().await;
        let _ = child.kill().await;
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

fn escape_sh_single(s: &str) -> String {
    s.replace('\'', "'\\''")
}

async fn save_binary_attachment(
    rootfs: &str,
    safe_name: &str,
    source_path: Option<&str>,
    base64_data: &str,
) -> Result<String> {
    let dir_host = format!("{rootfs}/tmp/agy-attachments");
    let host_path = format!("{dir_host}/{safe_name}");
    let chroot_path = format!("/tmp/agy-attachments/{safe_name}");
    let dir_esc = escape_sh_single(&dir_host);
    let host_esc = escape_sh_single(&host_path);

    if let Some(src) = source_path.map(str::trim).filter(|s| !s.is_empty()) {
        let src_esc = escape_sh_single(src);
        let cp_cmd = format!(
            "mkdir -p '{dir_esc}' && chmod 1777 '{dir_esc}' && cp -f '{src_esc}' '{host_esc}' && chmod 644 '{host_esc}'"
        );
        if let Ok(output) = Command::new("su").args(["-M", "-c", &cp_cmd]).output().await {
            if output.status.success() {
                return Ok(chroot_path);
            }
        }
    }

    if !base64_data.is_empty() {
        let bytes = decode_base64_simple(base64_data)
            .ok_or_else(|| anyhow!("invalid base64 attachment payload"))?;
        let write_cmd = format!(
            "mkdir -p '{dir_esc}' && chmod 1777 '{dir_esc}' && cat > '{host_esc}' && chmod 644 '{host_esc}'"
        );
        let mut child = Command::new("su")
            .args(["-M", "-c", &write_cmd])
            .stdin(Stdio::piped())
            .stdout(Stdio::piped())
            .stderr(Stdio::piped())
            .spawn()
            .context("failed to spawn su -M for attachment write")?;
        if let Some(mut stdin) = child.stdin.take() {
            stdin.write_all(&bytes).await?;
            stdin.shutdown().await?;
        }
        let out = child.wait_with_output().await?;
        if out.status.success() {
            return Ok(chroot_path);
        }
        let err = String::from_utf8_lossy(&out.stderr).trim().to_string();
        bail!("su write exited {}: {err}", out.status);
    }

    bail!("no readable source_path or attachment bytes available")
}

fn decode_base64_simple(input: &str) -> Option<Vec<u8>> {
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

fn parse_session_meta(v: &Value, workspace: &str) -> SessionMeta {
    let session_id = v
        .get("sessionId")
        .and_then(|x| x.as_str())
        .unwrap_or("default")
        .to_string();
    let tier_name = v
        .pointer("/_meta/antigravity/tier/name")
        .and_then(|x| x.as_str())
        .unwrap_or("")
        .to_string();
    let current_model = v
        .pointer("/models/currentModelId")
        .and_then(|x| x.as_str())
        .unwrap_or("")
        .to_string();
    let models = v
        .pointer("/models/availableModels")
        .and_then(|x| x.as_array())
        .map(|arr| {
            arr.iter()
                .map(|m| ModelInfo {
                    id: m.get("modelId").and_then(|x| x.as_str()).unwrap_or("").to_string(),
                    name: m.get("name").and_then(|x| x.as_str()).unwrap_or("").to_string(),
                })
                .filter(|m| !m.id.is_empty())
                .collect()
        })
        .unwrap_or_default();
    let current_mode = v
        .pointer("/modes/currentModeId")
        .and_then(|x| x.as_str())
        .unwrap_or("default")
        .to_string();
    let modes = v
        .pointer("/modes/availableModes")
        .and_then(|x| x.as_array())
        .map(|arr| {
            arr.iter()
                .map(|m| ModeInfo {
                    id: m.get("id").and_then(|x| x.as_str()).unwrap_or("").to_string(),
                    name: m.get("name").and_then(|x| x.as_str()).unwrap_or("").to_string(),
                    description: m
                        .get("description")
                        .and_then(|x| x.as_str())
                        .unwrap_or("")
                        .to_string(),
                })
                .filter(|m| !m.id.is_empty())
                .collect()
        })
        .unwrap_or_default();

    SessionMeta {
        session_id,
        workspace: workspace.to_string(),
        tier_name,
        current_model,
        models,
        current_mode,
        modes,
    }
}

fn normalize_step_status(raw: &str) -> String {
    match raw.trim().to_lowercase().as_str() {
        "done" | "completed" | "complete" | "success" => "done".to_string(),
        "in_progress" | "running" | "active" => "in_progress".to_string(),
        "skipped" | "skip" => "skipped".to_string(),
        "failed" | "error" => "failed".to_string(),
        _ => "pending".to_string(),
    }
}

fn is_update_steps_tool(title: &str, kind: Option<&str>, raw_input: Option<&Value>) -> bool {
    let t = title.to_lowercase();
    if t.contains("update_steps") || t.contains("update steps") {
        return true;
    }
    if kind
        .map(|k| {
            let kl = k.to_lowercase();
            kl.contains("update_steps") || kl.contains("update steps")
        })
        .unwrap_or(false)
    {
        return true;
    }
    if let Some(v) = raw_input {
        if v.get("steps").or_else(|| v.pointer("/args/steps")).is_some() {
            return true;
        }
    }
    false
}

fn parse_plan_steps_array(arr: &[Value]) -> Vec<PlanStep> {
    arr.iter()
        .filter_map(|e| {
            let content = e
                .get("content")
                .or_else(|| e.get("title"))
                .and_then(|x| x.as_str())
                .unwrap_or("")
                .trim()
                .to_string();
            if content.is_empty() {
                return None;
            }
            let status_raw = e.get("status").and_then(|x| x.as_str()).unwrap_or("pending");
            let priority = e
                .get("priority")
                .and_then(|x| x.as_str())
                .unwrap_or("medium")
                .to_string();
            Some(PlanStep {
                content,
                status: normalize_step_status(status_raw),
                priority,
            })
        })
        .collect()
}

fn extract_update_steps(
    title: &str,
    kind: Option<&str>,
    raw_input: Option<&Value>,
) -> Option<Vec<PlanStep>> {
    if !is_update_steps_tool(title, kind, raw_input) {
        return None;
    }
    let steps_val = raw_input.and_then(|v| v.get("steps").or_else(|| v.pointer("/args/steps")))?;
    let parsed_val;
    let arr = match steps_val {
        Value::Array(a) => a,
        Value::String(s) => {
            parsed_val = serde_json::from_str::<Value>(s).ok()?;
            parsed_val.as_array()?
        }
        _ => return None,
    };
    let steps = parse_plan_steps_array(arr);
    if steps.is_empty() {
        None
    } else {
        Some(steps)
    }
}

struct TranscriptTokenStats {
    last_step_index: u64,
    input_tokens: u64,
    cache_read_tokens: u64,
    output_tokens: u64,
    matched_steps: usize,
}

fn compute_cache_hit_rate(input_tokens: u64, cache_read_tokens: u64) -> Option<f64> {
    let total = input_tokens.saturating_add(cache_read_tokens);
    if total == 0 {
        None
    } else {
        Some((cache_read_tokens as f64 / total as f64).clamp(0.0, 1.0))
    }
}

fn parse_acp_usage(val: &Value) -> Option<(u64, u64, u64)> {
    let u = val
        .get("usage")
        .or_else(|| val.pointer("/_meta/antigravity/usage"))
        .unwrap_or(val);
    let inp = u
        .get("inputTokens")
        .or_else(|| u.get("input_tokens"))
        .and_then(|v| v.as_u64());
    let cr = u
        .get("cachedReadTokens")
        .or_else(|| u.get("cache_read_tokens"))
        .and_then(|v| v.as_u64());
    let out = u
        .get("outputTokens")
        .or_else(|| u.get("output_tokens"))
        .and_then(|v| v.as_u64());
    let thought = u
        .get("thoughtTokens")
        .or_else(|| u.get("thought_tokens"))
        .and_then(|v| v.as_u64());
    if inp.is_none() && cr.is_none() && out.is_none() && thought.is_none() {
        return None;
    }
    let raw_in = inp.unwrap_or(0);
    let cached = cr.unwrap_or(0);
    let uncached = if raw_in >= cached && cached > 0 {
        raw_in - cached
    } else {
        raw_in
    };
    let total_out = out.unwrap_or(0).saturating_add(thought.unwrap_or(0));
    Some((uncached, cached, total_out))
}

async fn read_transcript_tail_stats(
    rootfs: &str,
    session_id: &str,
    after_step_index: Option<u64>,
) -> Option<TranscriptTokenStats> {
    if session_id.is_empty()
        || !session_id
            .chars()
            .all(|c| c.is_ascii_alphanumeric() || c == '-' || c == '_')
    {
        return None;
    }
    let path = format!(
        "{rootfs}/root/.gemini/antigravity-cli/brain/{session_id}/.system_generated/logs/transcript.jsonl"
    );
    let cmd = format!("tail -n 120 '{}' 2>/dev/null", escape_sh_single(&path));
    let mut cmd_builder = Command::new("su");
    cmd_builder.args(["-M", "-c", &cmd]).kill_on_drop(true);
    let output = tokio::time::timeout(Duration::from_secs(4), cmd_builder.output())
        .await
        .ok()?
        .ok()?;
    if !output.status.success() {
        return None;
    }
    let text = String::from_utf8_lossy(&output.stdout);

    struct ParsedRow {
        step_index: u64,
        is_user: bool,
        is_planner: bool,
        inp: Option<u64>,
        cache_read: Option<u64>,
        out: Option<u64>,
    }

    let mut rows = Vec::new();
    let mut last_step_index = 0u64;
    for line in text.lines() {
        let trimmed = line.trim();
        if trimmed.is_empty() || !trimmed.starts_with('{') {
            continue;
        }
        let Ok(v) = serde_json::from_str::<Value>(trimmed) else {
            continue;
        };
        let step_index = v.get("step_index").and_then(|x| x.as_u64()).unwrap_or(0);
        if step_index > last_step_index {
            last_step_index = step_index;
        }
        let typ = v.get("type").and_then(|x| x.as_str()).unwrap_or("");
        rows.push(ParsedRow {
            step_index,
            is_user: typ == "USER_INPUT",
            is_planner: typ == "PLANNER_RESPONSE",
            inp: v.get("input_tokens").and_then(|x| x.as_u64()),
            cache_read: v.get("cache_read_tokens").and_then(|x| x.as_u64()),
            out: v.get("output_tokens").and_then(|x| x.as_u64()),
        });
    }

    if rows.is_empty() {
        return None;
    }

    let mut input_tokens = 0u64;
    let mut cache_read_tokens = 0u64;
    let mut output_tokens = 0u64;
    let mut matched_steps = 0usize;

    if let Some(base) = after_step_index {
        for r in &rows {
            if r.step_index > base
                && r.is_planner
                && (r.inp.is_some() || r.cache_read.is_some() || r.out.is_some())
            {
                input_tokens = input_tokens.saturating_add(r.inp.unwrap_or(0));
                cache_read_tokens = cache_read_tokens.saturating_add(r.cache_read.unwrap_or(0));
                output_tokens = output_tokens.saturating_add(r.out.unwrap_or(0));
                matched_steps += 1;
            }
        }
    } else {
        let start_idx = rows
            .iter()
            .rposition(|r| r.is_user)
            .map(|i| i + 1)
            .unwrap_or(0);
        for r in &rows[start_idx..] {
            if r.is_planner && (r.inp.is_some() || r.cache_read.is_some() || r.out.is_some()) {
                input_tokens = input_tokens.saturating_add(r.inp.unwrap_or(0));
                cache_read_tokens = cache_read_tokens.saturating_add(r.cache_read.unwrap_or(0));
                output_tokens = output_tokens.saturating_add(r.out.unwrap_or(0));
                matched_steps += 1;
            }
        }
        if matched_steps == 0 {
            if let Some(r) = rows
                .iter()
                .rev()
                .find(|r| r.is_planner && (r.inp.is_some() || r.cache_read.is_some() || r.out.is_some()))
            {
                input_tokens = r.inp.unwrap_or(0);
                cache_read_tokens = r.cache_read.unwrap_or(0);
                output_tokens = r.out.unwrap_or(0);
                matched_steps = 1;
            }
        }
    }

    Some(TranscriptTokenStats {
        last_step_index,
        input_tokens,
        cache_read_tokens,
        output_tokens,
        matched_steps,
    })
}

fn handle_session_update(
    params: &Value,
    tx: &broadcast::Sender<CoreEvent>,
    rootfs: &str,
    active_sid: &Arc<std::sync::Mutex<String>>,
) {
    let update = params.get("update").unwrap_or(params);
    let kind = update
        .get("sessionUpdate")
        .and_then(|v| v.as_str())
        .unwrap_or("");

    match kind {
        "user_message_chunk" => {
            if let Some(content) = update.get("content") {
                if content.get("type").and_then(|v| v.as_str()) == Some("image") {
                    if let Some(data) = content.get("data").and_then(|v| v.as_str()) {
                        let mime_type = content
                            .get("mimeType")
                            .and_then(|v| v.as_str())
                            .unwrap_or("image/png")
                            .to_string();
                        let _ = tx.send(CoreEvent::UserImageChunk {
                            data: data.to_string(),
                            mime_type,
                        });
                        return;
                    }
                }
            }
            if let Some(text) = extract_chunk_text(update) {
                let _ = tx.send(CoreEvent::UserTextChunk { text });
            }
        }
        "agent_message_chunk" => {
            if let Some(text) = extract_chunk_text(update) {
                let _ = tx.send(CoreEvent::AgentTextChunk { text });
            }
        }
        "agent_thought_chunk" => {
            if let Some(text) = extract_chunk_text(update) {
                let _ = tx.send(CoreEvent::AgentThoughtChunk { text });
            }
        }
        "tool_call" | "tool_call_update" => {
            let id = update
                .get("toolCallId")
                .and_then(|v| v.as_str())
                .unwrap_or("tool")
                .to_string();
            let title = update
                .get("title")
                .and_then(|v| v.as_str())
                .unwrap_or("Tool")
                .to_string();
            let status = update
                .get("status")
                .and_then(|v| v.as_str())
                .unwrap_or("in_progress")
                .to_string();
            let tool_kind = update.get("kind").and_then(|v| v.as_str()).map(String::from);
            let raw_input = update.get("rawInput").cloned();
            let raw_output = update.get("rawOutput").cloned();
            if let Some(steps) = extract_update_steps(&title, tool_kind.as_deref(), raw_input.as_ref()) {
                let _ = tx.send(CoreEvent::PlanUpdate { steps });
                return;
            }
            if is_update_steps_tool(&title, tool_kind.as_deref(), raw_input.as_ref()) {
                return;
            }
            let _ = tx.send(CoreEvent::ToolCall {
                id,
                title,
                status,
                kind: tool_kind,
                raw_input,
                raw_output,
            });
        }
        "plan" => {
            let steps = update
                .get("entries")
                .and_then(|v| v.as_array())
                .map(|arr| parse_plan_steps_array(arr))
                .unwrap_or_default();
            let _ = tx.send(CoreEvent::PlanUpdate { steps });
        }
        "session_info_update" => {
            if let Some(title) = update.get("title").and_then(|v| v.as_str()) {
                let trimmed = title.trim();
                if !trimmed.is_empty() {
                    let _ = tx.send(CoreEvent::SessionInfoUpdate {
                        title: trimmed.to_string(),
                    });
                }
            }
        }
        "usage_update" => {
            let used = update.get("used").and_then(|v| v.as_u64());
            let size = update.get("size").and_then(|v| v.as_u64());
            let quota_text = update
                .pointer("/_meta/antigravity/quota")
                .or_else(|| update.get("quota"))
                .map(|q| q.to_string());
            let acp_usage = parse_acp_usage(update);
            let (input_tokens, cache_read_tokens, output_tokens, cache_hit_rate) =
                if let Some((inp, cr, out)) = acp_usage {
                    (
                        Some(inp),
                        Some(cr),
                        Some(out),
                        compute_cache_hit_rate(inp, cr),
                    )
                } else {
                    (None, None, None, None)
                };
            let _ = tx.send(CoreEvent::UsageUpdate {
                used,
                size,
                quota_text,
                raw: update.clone(),
                cache_hit_rate,
                cache_read_tokens,
                input_tokens,
                output_tokens,
            });
            if cache_hit_rate.is_none() {
                let sid = active_sid
                    .lock()
                    .ok()
                    .map(|g| g.clone())
                    .unwrap_or_default();
                if !sid.is_empty() {
                    let rf = rootfs.to_string();
                    let tx_bg = tx.clone();
                    let raw_bg = update.clone();
                    tokio::spawn(async move {
                        if let Some(stats) = read_transcript_tail_stats(&rf, &sid, None).await {
                            if stats.matched_steps > 0 {
                                if let Some(rate) = compute_cache_hit_rate(
                                    stats.input_tokens,
                                    stats.cache_read_tokens,
                                ) {
                                    let _ = tx_bg.send(CoreEvent::UsageUpdate {
                                        used: None,
                                        size: None,
                                        quota_text: None,
                                        raw: raw_bg,
                                        cache_hit_rate: Some(rate),
                                        cache_read_tokens: Some(stats.cache_read_tokens),
                                        input_tokens: Some(stats.input_tokens),
                                        output_tokens: Some(stats.output_tokens),
                                    });
                                }
                            }
                        }
                    });
                }
            }
        }
        _ => {}
    }
}

fn extract_chunk_text(update: &Value) -> Option<String> {
    if let Some(text) = update.pointer("/content/text").and_then(|v| v.as_str()) {
        return Some(text.to_string());
    }
    if let Some(text) = update.get("text").and_then(|v| v.as_str()) {
        return Some(text.to_string());
    }
    None
}

fn handle_permission_request(rpc_id: Value, params: &Value, tx: &broadcast::Sender<CoreEvent>) {
    let title = params
        .pointer("/toolCall/title")
        .and_then(|v| v.as_str())
        .unwrap_or("Tool permission requested")
        .to_string();

    let options = params
        .get("options")
        .and_then(|v| v.as_array())
        .map(|arr| {
            arr.iter()
                .map(|o| PermissionOption {
                    option_id: o
                        .get("optionId")
                        .and_then(|v| v.as_str())
                        .unwrap_or("")
                        .to_string(),
                    name: o
                        .get("name")
                        .and_then(|v| v.as_str())
                        .unwrap_or("Allow")
                        .to_string(),
                    kind: o
                        .get("kind")
                        .and_then(|v| v.as_str())
                        .unwrap_or("allow_once")
                        .to_string(),
                })
                .collect()
        })
        .unwrap_or_default();

    let _ = tx.send(CoreEvent::PermissionRequest {
        rpc_id,
        title,
        options,
    });
}

#[derive(Default)]
pub struct ReplayAccumulator {
    pub messages: Vec<ReplayMessage>,
    pub plan: Vec<PlanStep>,
    pub usage_used: Option<u64>,
    pub usage_size: Option<u64>,
    pub total_images_saved: usize,
}

fn truncate_utf8(s: &str, max_bytes: usize) -> String {
    if s.len() <= max_bytes {
        return s.to_string();
    }
    let mut end = 0;
    for (idx, _) in s.char_indices() {
        if idx > max_bytes {
            break;
        }
        end = idx;
    }
    let mut out = s[..end].to_string();
    out.push_str("\n… [truncated]");
    out
}

fn append_capped(buf: &mut String, chunk: &str, max_bytes: usize) {
    if buf.len() >= max_bytes {
        return;
    }
    let remaining = max_bytes - buf.len();
    if chunk.len() <= remaining {
        buf.push_str(chunk);
    } else {
        buf.push_str(&truncate_utf8(chunk, remaining));
    }
}

impl ReplayAccumulator {
    fn ensure_role(&mut self, role: &str) -> &mut ReplayMessage {
        let need_new = self
            .messages
            .last()
            .map(|m| m.role != role)
            .unwrap_or(true);
        if need_new {
            self.messages.push(ReplayMessage {
                role: role.to_string(),
                text: String::new(),
                thought: String::new(),
                tool_calls: Vec::new(),
                image_count: 0,
                images: Vec::new(),
            });
        }
        self.messages.last_mut().expect("message pushed above")
    }

    pub fn push_user_text(&mut self, text: &str) {
        let msg = self.ensure_role("user");
        if !msg.text.is_empty() && msg.text.ends_with(']') && !text.starts_with('\n') {
            append_capped(&mut msg.text, "\n", 24_000);
        }
        append_capped(&mut msg.text, text, 24_000);
    }

    pub fn push_user_image(&mut self, data: Option<String>, mime_type: Option<String>) {
        let can_save_more = self.total_images_saved < 24;
        let saved = {
            let msg = self.ensure_role("user");
            msg.image_count += 1;
            if let Some(d) = data {
                if can_save_more
                    && !d.is_empty()
                    && d.len() <= 4_500_000
                    && msg.images.len() < 6
                {
                    msg.images.push(ReplayImage {
                        data: d,
                        mime_type: mime_type.unwrap_or_else(|| "image/png".to_string()),
                    });
                    true
                } else {
                    false
                }
            } else {
                false
            }
        };
        if saved {
            self.total_images_saved += 1;
        }
    }

    pub fn push_agent_text(&mut self, text: &str) {
        let msg = self.ensure_role("agent");
        append_capped(&mut msg.text, text, 32_000);
    }

    pub fn push_agent_thought(&mut self, text: &str) {
        let msg = self.ensure_role("agent");
        append_capped(&mut msg.thought, text, 12_000);
    }

    pub fn push_tool_call(
        &mut self,
        id: String,
        title: String,
        status: String,
        kind: Option<String>,
        raw_input: Option<Value>,
        raw_output: Option<Value>,
    ) {
        let msg = self.ensure_role("agent");
        let input_preview = raw_input.map(|v| truncate_utf8(&v.to_string(), 1_500));
        let output_preview = raw_output.map(|v| truncate_utf8(&v.to_string(), 1_500));

        if let Some(existing) = msg.tool_calls.iter_mut().find(|t| t.id == id) {
            existing.title = title;
            existing.status = status;
            if kind.is_some() {
                existing.kind = kind;
            }
            if input_preview.is_some() {
                existing.raw_input_preview = input_preview;
            }
            if output_preview.is_some() {
                existing.raw_output_preview = output_preview;
            }
        } else if msg.tool_calls.len() < 40 {
            msg.tool_calls.push(ReplayToolCall {
                id,
                title,
                status,
                kind,
                raw_input_preview: input_preview,
                raw_output_preview: output_preview,
            });
        }
    }
}

fn apply_replay_update(acc: &mut ReplayAccumulator, params: &Value) {
    let update = params.get("update").unwrap_or(params);
    let kind = update
        .get("sessionUpdate")
        .and_then(|v| v.as_str())
        .unwrap_or("");

    match kind {
        "user_message_chunk" => {
            if let Some(content) = update.get("content") {
                if content.get("type").and_then(|v| v.as_str()) == Some("image") {
                    let data = content
                        .get("data")
                        .or_else(|| content.pointer("/source/data"))
                        .and_then(|v| v.as_str())
                        .map(String::from);
                    let mime_type = content
                        .get("mimeType")
                        .or_else(|| content.get("mime_type"))
                        .or_else(|| content.pointer("/source/media_type"))
                        .and_then(|v| v.as_str())
                        .map(String::from);
                    acc.push_user_image(data, mime_type);
                    return;
                }
            }
            if let Some(text) = extract_chunk_text(update) {
                acc.push_user_text(&text);
            }
        }
        "agent_message_chunk" => {
            if let Some(text) = extract_chunk_text(update) {
                acc.push_agent_text(&text);
            }
        }
        "agent_thought_chunk" => {
            if let Some(text) = extract_chunk_text(update) {
                acc.push_agent_thought(&text);
            }
        }
        "tool_call" | "tool_call_update" => {
            let id = update
                .get("toolCallId")
                .and_then(|v| v.as_str())
                .unwrap_or("tool")
                .to_string();
            let title = update
                .get("title")
                .and_then(|v| v.as_str())
                .unwrap_or("Tool")
                .to_string();
            let status = update
                .get("status")
                .and_then(|v| v.as_str())
                .unwrap_or("in_progress")
                .to_string();
            let tool_kind = update.get("kind").and_then(|v| v.as_str()).map(String::from);
            let raw_input = update.get("rawInput").cloned();
            let raw_output = update.get("rawOutput").cloned();
            if let Some(steps) = extract_update_steps(&title, tool_kind.as_deref(), raw_input.as_ref()) {
                acc.plan = steps;
                return;
            }
            if is_update_steps_tool(&title, tool_kind.as_deref(), raw_input.as_ref()) {
                return;
            }
            acc.push_tool_call(id, title, status, tool_kind, raw_input, raw_output);
        }
        "plan" => {
            acc.plan = update
                .get("entries")
                .and_then(|v| v.as_array())
                .map(|arr| parse_plan_steps_array(arr))
                .unwrap_or_default();
        }
        "usage_update" => {
            acc.usage_used = update.get("used").and_then(|v| v.as_u64());
            acc.usage_size = update.get("size").and_then(|v| v.as_u64());
        }
        _ => {}
    }
}
