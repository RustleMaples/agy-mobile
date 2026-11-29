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
        session_id: String,
        workspace: String,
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
