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
    pub base64_data: String,
    pub is_image: bool,
    #[serde(default)]
    pub is_binary: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct QuotaItem {
    pub group: String,
    pub limit_name: String,
    pub remaining: String,
    pub percent: Option<f64>,
    pub reset_at: String,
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
    UsageUpdate {
        used: Option<u64>,
        size: Option<u64>,
        quota_text: Option<String>,
        raw: Value,
    },
    PermissionRequest {
        rpc_id: Value,
        title: String,
        options: Vec<PermissionOption>,
    },
    TurnComplete {
        stop_reason: String,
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
