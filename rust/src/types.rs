use serde::{Deserialize, Serialize};
use serde_json::Value;

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct EnvStatus {
    pub root_available: bool,
    pub root_id: String,
    pub rootfs_path: String,
    pub rootfs_installed: bool,
    pub chroot_mounted: bool,
    pub agy_installed: bool,
    pub agy_version: String,
    pub session_active: bool,
    pub session_id: Option<String>,
    pub workspace: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ModelInfo {
    pub id: String,
    pub name: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ModeInfo {
    pub id: String,
    pub name: String,
    pub description: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct PlanStep {
    pub content: String,
    pub status: String,
    pub priority: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct AttachmentInput {
    pub name: String,
    pub mime_type: String,
    #[serde(default)]
    pub base64_data: String,
    pub is_image: bool,
    #[serde(default)]
    pub is_binary: bool,
    #[serde(default)]
    pub source_path: Option<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct QuotaItem {
    pub group: String,
    pub limit_name: String,
    pub remaining: String,
    pub percent: Option<f64>,
    pub reset_at: String,
    #[serde(default)]
    pub window: String,
    #[serde(default)]
    pub disabled: bool,
    #[serde(default)]
    pub description: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct SessionSummary {
    pub session_id: String,
    pub title: String,
    pub cwd: String,
    pub updated_at: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct SessionMeta {
    pub session_id: String,
    pub workspace: String,
    pub tier_name: String,
    pub current_model: String,
    pub models: Vec<ModelInfo>,
    pub current_mode: String,
    pub modes: Vec<ModeInfo>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(tag = "type", rename_all = "snake_case")]
pub enum CoreEvent {
    StatusChanged {
        status: EnvStatus,
    },
    SetupLog {
        line: String,
    },
    LoginUrl {
        url: String,
    },
    SessionStarted {
        meta: SessionMeta,
    },
    UserTextChunk {
        text: String,
    },
    UserImageChunk {
        data: String,
        mime_type: String,
    },
    AgentTextChunk {
        text: String,
    },
    AgentThoughtChunk {
        text: String,
    },
    ToolCall {
        id: String,
        title: String,
        status: String,
        kind: Option<String>,
        raw_input: Option<Value>,
        raw_output: Option<Value>,
    },
    PlanUpdate {
        steps: Vec<PlanStep>,
    },
    SessionInfoUpdate {
        title: String,
    },
    UsageUpdate {
        used: Option<u64>,
        size: Option<u64>,
        quota_text: Option<String>,
        raw: Value,
        #[serde(skip_serializing_if = "Option::is_none")]
        cache_hit_rate: Option<f64>,
        #[serde(skip_serializing_if = "Option::is_none")]
        cache_read_tokens: Option<u64>,
        #[serde(skip_serializing_if = "Option::is_none")]
        input_tokens: Option<u64>,
        #[serde(skip_serializing_if = "Option::is_none")]
        output_tokens: Option<u64>,
    },
    PermissionRequest {
        rpc_id: Value,
        title: String,
        options: Vec<PermissionOption>,
    },
    TurnComplete {
        stop_reason: String,
        #[serde(skip_serializing_if = "Option::is_none")]
        output_tokens: Option<u64>,
        #[serde(skip_serializing_if = "Option::is_none")]
        input_tokens: Option<u64>,
        #[serde(skip_serializing_if = "Option::is_none")]
        cache_read_tokens: Option<u64>,
        #[serde(skip_serializing_if = "Option::is_none")]
        cache_hit_rate: Option<f64>,
        #[serde(skip_serializing_if = "Option::is_none")]
        output_tok_per_sec: Option<f64>,
        #[serde(skip_serializing_if = "Option::is_none")]
        generation_ms: Option<u64>,
    },
    Error {
        message: String,
    },
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct PermissionOption {
    pub option_id: String,
    pub name: String,
    pub kind: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ReplayToolCall {
    pub id: String,
    pub title: String,
    pub status: String,
    pub kind: Option<String>,
    pub raw_input_preview: Option<String>,
    pub raw_output_preview: Option<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ReplayImage {
    pub data: String,
    pub mime_type: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ReplayMessage {
    pub role: String,
    pub text: String,
    pub thought: String,
    pub tool_calls: Vec<ReplayToolCall>,
    pub image_count: usize,
    #[serde(default)]
    pub images: Vec<ReplayImage>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct SessionLoadSnapshot {
    pub meta: SessionMeta,
    pub messages: Vec<ReplayMessage>,
    pub total_messages: usize,
    pub plan: Vec<PlanStep>,
    pub usage_used: Option<u64>,
    pub usage_size: Option<u64>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub cache_hit_rate: Option<f64>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub cache_read_tokens: Option<u64>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub input_tokens: Option<u64>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub output_tokens: Option<u64>,
}
