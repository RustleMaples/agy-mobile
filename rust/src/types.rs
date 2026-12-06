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

// --- Customizations, Plugins, Marketplace & Sidecar Types ---

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct PluginSkillInfo {
    pub name: String,
    pub description: String,
    pub path: String,
    #[serde(default)]
    pub disable_slash_command: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct PluginRuleInfo {
    pub name: String,
    pub path: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct PluginAgentInfo {
    pub name: String,
    pub description: String,
    pub path: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct PluginMcpServerInfo {
    pub key: String,
    pub server_name: String,
    #[serde(default)]
    pub command: String,
    #[serde(default)]
    pub args: Vec<String>,
    #[serde(default)]
    pub url: String,
    #[serde(default)]
    pub disabled: bool,
    #[serde(default)]
    pub env_keys: Vec<String>,
    #[serde(default)]
    pub missing_env_keys: Vec<String>,
    #[serde(default)]
    pub requires_auth: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct SidecarViewInfo {
    pub path: String,
    pub entrypoint: String,
    pub title: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct PluginSidecarInfo {
    pub id: String,
    pub sidecar_dir: String,
    pub display_name: String,
    #[serde(default)]
    pub description: String,
    #[serde(default)]
    pub has_web_ui: bool,
    #[serde(default)]
    pub views: Vec<SidecarViewInfo>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct InstalledPluginInfo {
    pub dir: String,
    pub name: String,
    pub display_name: String,
    #[serde(default)]
    pub description: String,
    pub path: String,
    pub scope: String, // "builtin" | "global" | "workspace"
    pub enabled: bool,
    #[serde(default)]
    pub disabled_by_default: bool,
    #[serde(default)]
    pub logo_data_uri: String,
    #[serde(default)]
    pub readme: String,
    #[serde(default)]
    pub suggested_prompts: Vec<String>,
    #[serde(default)]
    pub skills: Vec<PluginSkillInfo>,
    #[serde(default)]
    pub rules: Vec<PluginRuleInfo>,
    #[serde(default)]
    pub agents: Vec<PluginAgentInfo>,
    #[serde(default)]
    pub has_hooks: bool,
    #[serde(default)]
    pub mcp_servers: Vec<PluginMcpServerInfo>,
    #[serde(default)]
    pub sidecars: Vec<PluginSidecarInfo>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct StandaloneSkillInfo {
    pub name: String,
    pub description: String,
    pub scope: String, // "builtin" | "global" | "workspace" | "plugin"
    #[serde(default)]
    pub plugin_name: String,
    pub path: String,
    #[serde(default)]
    pub disable_slash_command: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct StandaloneRuleInfo {
    pub name: String,
    pub scope: String,
    #[serde(default)]
    pub plugin_name: String,
    pub path: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct StandaloneMcpInfo {
    pub name: String,
    #[serde(default)]
    pub command: String,
    #[serde(default)]
    pub args: Vec<String>,
    #[serde(default)]
    pub url: String,
    #[serde(default)]
    pub disabled: bool,
    #[serde(default)]
    pub env_keys: Vec<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize, Default)]
pub struct CustomizationsSnapshot {
    #[serde(default)]
    pub plugins: Vec<InstalledPluginInfo>,
    #[serde(default)]
    pub skills: Vec<StandaloneSkillInfo>,
    #[serde(default)]
    pub rules: Vec<StandaloneRuleInfo>,
    #[serde(default)]
    pub mcp_servers: Vec<StandaloneMcpInfo>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct MarketplacePluginInfo {
    pub id: String,
    pub marketplace: String,
    pub install_spec: String,
    pub name: String,
    #[serde(default)]
    pub publisher: String,
    #[serde(default)]
    pub shelf: String,
    #[serde(default)]
    pub description: String,
    #[serde(default)]
    pub logo_url: String,
    #[serde(default)]
    pub guide_url: String,
}

// --- MCP Apps Types ---

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct McpAppEntrypointInfo {
    pub entrypoint_type: String, // "aux_pane" | "global" | "file"
    #[serde(default)]
    pub title: String,
    #[serde(default)]
    pub extensions: Vec<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct McpAppToolInfo {
    pub server_key: String,
    #[serde(default)]
    pub plugin_dir: String,
    pub tool_name: String,
    #[serde(default)]
    pub title: String,
    #[serde(default)]
    pub description: String,
    pub resource_uri: String,
    #[serde(default)]
    pub visibility: Vec<String>,
    #[serde(default)]
    pub entrypoints: Vec<McpAppEntrypointInfo>,
}

// --- Workspace & Side Panel Types ---

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct WorkspaceFileEntry {
    pub name: String,
    pub path: String,
    pub is_dir: bool,
    #[serde(default)]
    pub size: u64,
    #[serde(default)]
    pub ext: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct GitFileDiff {
    pub path: String,
    pub status: String,
    pub added: usize,
    pub deleted: usize,
    pub diff: String,
}

#[derive(Debug, Clone, Serialize, Deserialize, Default)]
pub struct GitReviewSummary {
    pub is_git_repo: bool,
    #[serde(default)]
    pub branch: String,
    #[serde(default)]
    pub total_added: usize,
    #[serde(default)]
    pub total_deleted: usize,
    #[serde(default)]
    pub files: Vec<GitFileDiff>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ArtifactInfo {
    pub id: String,
    pub title: String,
    pub filename: String,
    pub path: String,
    #[serde(default)]
    pub summary: String,
    #[serde(default)]
    pub size: u64,
    #[serde(default)]
    pub updated_at: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ProjectInfo {
    pub id: String,
    pub name: String,
    pub path: String,
}
