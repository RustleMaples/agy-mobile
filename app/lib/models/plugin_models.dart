import 'dart:convert';
import 'dart:typed_data';

class PluginSkillInfo {
  final String name;
  final String description;
  final String path;
  final bool disableSlashCommand;

  const PluginSkillInfo({
    required this.name,
    required this.description,
    required this.path,
    this.disableSlashCommand = false,
  });

  factory PluginSkillInfo.fromJson(Map<String, dynamic> j) => PluginSkillInfo(
        name: (j['name'] ?? '').toString(),
        description: (j['description'] ?? '').toString(),
        path: (j['path'] ?? '').toString(),
        disableSlashCommand: j['disable_slash_command'] == true,
      );
}

class PluginRuleInfo {
  final String name;
  final String path;

  const PluginRuleInfo({required this.name, required this.path});

  factory PluginRuleInfo.fromJson(Map<String, dynamic> j) => PluginRuleInfo(
        name: (j['name'] ?? '').toString(),
        path: (j['path'] ?? '').toString(),
      );
}

class PluginAgentInfo {
  final String name;
  final String description;
  final String path;

  const PluginAgentInfo({
    required this.name,
    required this.description,
    required this.path,
  });

  factory PluginAgentInfo.fromJson(Map<String, dynamic> j) => PluginAgentInfo(
        name: (j['name'] ?? '').toString(),
        description: (j['description'] ?? '').toString(),
        path: (j['path'] ?? '').toString(),
      );
}

class PluginMcpServerInfo {
  final String key;
  final String serverName;
  final String command;
  final List<String> args;
  final String url;
  final bool disabled;
  final List<String> envKeys;
  final List<String> missingEnvKeys;
  final bool requiresAuth;

  const PluginMcpServerInfo({
    required this.key,
    required this.serverName,
    this.command = '',
    this.args = const [],
    this.url = '',
    this.disabled = false,
    this.envKeys = const [],
    this.missingEnvKeys = const [],
    this.requiresAuth = false,
  });

  factory PluginMcpServerInfo.fromJson(Map<String, dynamic> j) =>
      PluginMcpServerInfo(
        key: (j['key'] ?? '').toString(),
        serverName: (j['server_name'] ?? '').toString(),
        command: (j['command'] ?? '').toString(),
        args: (j['args'] as List? ?? []).map((e) => e.toString()).toList(),
        url: (j['url'] ?? '').toString(),
        disabled: j['disabled'] == true,
        envKeys:
            (j['env_keys'] as List? ?? []).map((e) => e.toString()).toList(),
        missingEnvKeys: (j['missing_env_keys'] as List? ?? [])
            .map((e) => e.toString())
            .toList(),
        requiresAuth: j['requires_auth'] == true,
      );
}

class SidecarViewInfo {
  final String path;
  final String entrypoint;
  final String title;

  const SidecarViewInfo({
    required this.path,
    required this.entrypoint,
    required this.title,
  });

  factory SidecarViewInfo.fromJson(Map<String, dynamic> j) => SidecarViewInfo(
        path: (j['path'] ?? '/').toString(),
        entrypoint: (j['entrypoint'] ?? '').toString(),
        title: (j['title'] ?? '').toString(),
      );
}

class PluginSidecarInfo {
  final String id;
  final String sidecarDir;
  final String displayName;
  final String description;
  final bool hasWebUi;
  final List<SidecarViewInfo> views;

  const PluginSidecarInfo({
    required this.id,
    required this.sidecarDir,
    required this.displayName,
    this.description = '',
    this.hasWebUi = false,
    this.views = const [],
  });

  factory PluginSidecarInfo.fromJson(Map<String, dynamic> j) =>
      PluginSidecarInfo(
        id: (j['id'] ?? '').toString(),
        sidecarDir: (j['sidecar_dir'] ?? '').toString(),
        displayName: (j['display_name'] ?? '').toString(),
        description: (j['description'] ?? '').toString(),
        hasWebUi: j['has_web_ui'] == true,
        views: (j['views'] as List? ?? [])
            .whereType<Map<String, dynamic>>()
            .map(SidecarViewInfo.fromJson)
            .toList(),
      );
}

class InstalledPluginInfo {
  final String dir;
  final String name;
  final String displayName;
  final String description;
  final String path;
  final String scope; // builtin | global | workspace
  final bool enabled;
  final bool disabledByDefault;
  final String logoDataUri;
  final String readme;
  final List<String> suggestedPrompts;
  final List<PluginSkillInfo> skills;
  final List<PluginRuleInfo> rules;
  final List<PluginAgentInfo> agents;
  final bool hasHooks;
  final List<PluginMcpServerInfo> mcpServers;
  final List<PluginSidecarInfo> sidecars;

  const InstalledPluginInfo({
    required this.dir,
    required this.name,
    required this.displayName,
    this.description = '',
    required this.path,
    required this.scope,
    required this.enabled,
    this.disabledByDefault = false,
    this.logoDataUri = '',
    this.readme = '',
    this.suggestedPrompts = const [],
    this.skills = const [],
    this.rules = const [],
    this.agents = const [],
    this.hasHooks = false,
    this.mcpServers = const [],
    this.sidecars = const [],
  });

  bool get needsAuth =>
      enabled && mcpServers.any((m) => !m.disabled && m.requiresAuth);

  Uint8List? get decodedRasterLogoBytes {
    if (!logoDataUri.startsWith('data:image/') ||
        logoDataUri.startsWith('data:image/svg+xml')) {
      return null;
    }
    final idx = logoDataUri.indexOf('base64,');
    if (idx < 0) return null;
    try {
      return base64Decode(logoDataUri.substring(idx + 7));
    } catch (_) {
      return null;
    }
  }

  String? get decodedSvgLogo {
    if (!logoDataUri.startsWith('data:image/svg+xml')) return null;
    final idx = logoDataUri.indexOf('base64,');
    if (idx < 0) return null;
    try {
      return utf8.decode(base64Decode(logoDataUri.substring(idx + 7)));
    } catch (_) {
      return null;
    }
  }

  factory InstalledPluginInfo.fromJson(Map<String, dynamic> j) =>
      InstalledPluginInfo(
        dir: (j['dir'] ?? '').toString(),
        name: (j['name'] ?? '').toString(),
        displayName: (j['display_name'] ?? j['name'] ?? '').toString(),
        description: (j['description'] ?? '').toString(),
        path: (j['path'] ?? '').toString(),
        scope: (j['scope'] ?? 'global').toString(),
        enabled: j['enabled'] != false,
        disabledByDefault: j['disabled_by_default'] == true,
        logoDataUri: (j['logo_data_uri'] ?? '').toString(),
        readme: (j['readme'] ?? '').toString(),
        suggestedPrompts: (j['suggested_prompts'] as List? ?? [])
            .map((e) => e.toString())
            .toList(),
        skills: (j['skills'] as List? ?? [])
            .whereType<Map<String, dynamic>>()
            .map(PluginSkillInfo.fromJson)
            .toList(),
        rules: (j['rules'] as List? ?? [])
            .whereType<Map<String, dynamic>>()
            .map(PluginRuleInfo.fromJson)
            .toList(),
        agents: (j['agents'] as List? ?? [])
            .whereType<Map<String, dynamic>>()
            .map(PluginAgentInfo.fromJson)
            .toList(),
        hasHooks: j['has_hooks'] == true,
        mcpServers: (j['mcp_servers'] as List? ?? [])
            .whereType<Map<String, dynamic>>()
            .map(PluginMcpServerInfo.fromJson)
            .toList(),
        sidecars: (j['sidecars'] as List? ?? [])
            .whereType<Map<String, dynamic>>()
            .map(PluginSidecarInfo.fromJson)
            .toList(),
      );
}

class StandaloneSkillInfo {
  final String name;
  final String description;
  final String scope; // builtin | global | workspace | plugin
  final String pluginName;
  final String path;
  final bool disableSlashCommand;

  const StandaloneSkillInfo({
    required this.name,
    required this.description,
    required this.scope,
    this.pluginName = '',
    required this.path,
    this.disableSlashCommand = false,
  });

  factory StandaloneSkillInfo.fromJson(Map<String, dynamic> j) =>
      StandaloneSkillInfo(
        name: (j['name'] ?? '').toString(),
        description: (j['description'] ?? '').toString(),
        scope: (j['scope'] ?? 'global').toString(),
        pluginName: (j['plugin_name'] ?? '').toString(),
        path: (j['path'] ?? '').toString(),
        disableSlashCommand: j['disable_slash_command'] == true,
      );
}

class StandaloneRuleInfo {
  final String name;
  final String scope;
  final String pluginName;
  final String path;

  const StandaloneRuleInfo({
    required this.name,
    required this.scope,
    this.pluginName = '',
    required this.path,
  });

  factory StandaloneRuleInfo.fromJson(Map<String, dynamic> j) =>
      StandaloneRuleInfo(
        name: (j['name'] ?? '').toString(),
        scope: (j['scope'] ?? 'global').toString(),
        pluginName: (j['plugin_name'] ?? '').toString(),
        path: (j['path'] ?? '').toString(),
      );
}

class StandaloneMcpInfo {
  final String name;
  final String command;
  final List<String> args;
  final String url;
  final bool disabled;
  final List<String> envKeys;

  const StandaloneMcpInfo({
    required this.name,
    this.command = '',
    this.args = const [],
    this.url = '',
    this.disabled = false,
    this.envKeys = const [],
  });

  factory StandaloneMcpInfo.fromJson(Map<String, dynamic> j) =>
      StandaloneMcpInfo(
        name: (j['name'] ?? '').toString(),
        command: (j['command'] ?? '').toString(),
        args: (j['args'] as List? ?? []).map((e) => e.toString()).toList(),
        url: (j['url'] ?? '').toString(),
        disabled: j['disabled'] == true,
        envKeys:
            (j['env_keys'] as List? ?? []).map((e) => e.toString()).toList(),
      );
}

class CustomizationsData {
  final List<InstalledPluginInfo> plugins;
  final List<StandaloneSkillInfo> skills;
  final List<StandaloneRuleInfo> rules;
  final List<StandaloneMcpInfo> mcpServers;
  final String? error;

  const CustomizationsData({
    this.plugins = const [],
    this.skills = const [],
    this.rules = const [],
    this.mcpServers = const [],
    this.error,
  });

  factory CustomizationsData.fromJson(Map<String, dynamic> j) =>
      CustomizationsData(
        plugins: (j['plugins'] as List? ?? [])
            .whereType<Map<String, dynamic>>()
            .map(InstalledPluginInfo.fromJson)
            .toList(),
        skills: (j['skills'] as List? ?? [])
            .whereType<Map<String, dynamic>>()
            .map(StandaloneSkillInfo.fromJson)
            .toList(),
        rules: (j['rules'] as List? ?? [])
            .whereType<Map<String, dynamic>>()
            .map(StandaloneRuleInfo.fromJson)
            .toList(),
        mcpServers: (j['mcp_servers'] as List? ?? [])
            .whereType<Map<String, dynamic>>()
            .map(StandaloneMcpInfo.fromJson)
            .toList(),
        error: j['error']?.toString(),
      );
}

class MarketplacePlugin {
  final String id;
  final String marketplace;
  final String installSpec;
  final String name;
  final String publisher;
  final String shelf;
  final String description;
  final String logoUrl;
  final String guideUrl;

  const MarketplacePlugin({
    required this.id,
    required this.marketplace,
    required this.installSpec,
    required this.name,
    this.publisher = '',
    this.shelf = '',
    this.description = '',
    this.logoUrl = '',
    this.guideUrl = '',
  });

  factory MarketplacePlugin.fromJson(Map<String, dynamic> j) =>
      MarketplacePlugin(
        id: (j['id'] ?? '').toString(),
        marketplace: (j['marketplace'] ?? '').toString(),
        installSpec: (j['install_spec'] ?? '').toString(),
        name: (j['name'] ?? '').toString(),
        publisher: (j['publisher'] ?? '').toString(),
        shelf: (j['shelf'] ?? '').toString(),
        description: (j['description'] ?? '').toString(),
        logoUrl: (j['logo_url'] ?? '').toString(),
        guideUrl: (j['guide_url'] ?? '').toString(),
      );
}

// --- MCP Apps Models ---

class McpAppEntrypoint {
  final String type; // aux_pane | global | file
  final String title;
  final List<String> extensions;

  const McpAppEntrypoint({
    required this.type,
    this.title = '',
    this.extensions = const [],
  });

  factory McpAppEntrypoint.fromJson(Map<String, dynamic> j) =>
      McpAppEntrypoint(
        type: (j['entrypoint_type'] ?? j['type'] ?? '').toString(),
        title: (j['title'] ?? '').toString(),
        extensions: (j['extensions'] as List? ?? [])
            .map((e) => e.toString().toLowerCase())
            .toList(),
      );
}

class McpAppTool {
  final String serverKey;
  final String pluginDir;
  final String toolName;
  final String title;
  final String description;
  final String resourceUri;
  final List<String> visibility;
  final List<McpAppEntrypoint> entrypoints;

  const McpAppTool({
    required this.serverKey,
    this.pluginDir = '',
    required this.toolName,
    this.title = '',
    this.description = '',
    required this.resourceUri,
    this.visibility = const [],
    this.entrypoints = const [],
  });

  bool get hasAuxPane => entrypoints.any((e) => e.type == 'aux_pane');
  bool get hasGlobal => entrypoints.any((e) => e.type == 'global');
  bool get hasFileViewer => entrypoints.any((e) => e.type == 'file');
  bool get isInlineEligible => !hasAuxPane && !hasGlobal && !hasFileViewer;

  String labelFor(String epType) {
    final ep = entrypoints.where((e) => e.type == epType).firstOrNull;
    if (ep != null && ep.title.isNotEmpty) return ep.title;
    return title.isNotEmpty ? title : toolName;
  }

  factory McpAppTool.fromJson(Map<String, dynamic> j) => McpAppTool(
        serverKey: (j['server_key'] ?? '').toString(),
        pluginDir: (j['plugin_dir'] ?? '').toString(),
        toolName: (j['tool_name'] ?? '').toString(),
        title: (j['title'] ?? '').toString(),
        description: (j['description'] ?? '').toString(),
        resourceUri: (j['resource_uri'] ?? '').toString(),
        visibility:
            (j['visibility'] as List? ?? []).map((e) => e.toString()).toList(),
        entrypoints: (j['entrypoints'] as List? ?? [])
            .whereType<Map<String, dynamic>>()
            .map(McpAppEntrypoint.fromJson)
            .toList(),
      );
}

class McpAppResourceContent {
  final String uri;
  final String mimeType;
  final String html;
  final bool prefersBorder;
  final Map<String, dynamic>? csp;

  const McpAppResourceContent({
    required this.uri,
    required this.mimeType,
    required this.html,
    this.prefersBorder = true,
    this.csp,
  });

  factory McpAppResourceContent.fromJson(Map<String, dynamic> j) =>
      McpAppResourceContent(
        uri: (j['uri'] ?? '').toString(),
        mimeType:
            (j['mime_type'] ?? 'text/html;profile=mcp-app').toString(),
        html: (j['html'] ?? '').toString(),
        prefersBorder: j['prefers_border'] != false,
        csp: j['csp'] is Map<String, dynamic>
            ? j['csp'] as Map<String, dynamic>
            : null,
      );
}

// --- Workspace & Side Panel Models ---

class WorkspaceFileEntry {
  final String name;
  final String path;
  final bool isDir;
  final int size;
  final String ext;

  const WorkspaceFileEntry({
    required this.name,
    required this.path,
    required this.isDir,
    this.size = 0,
    this.ext = '',
  });

  factory WorkspaceFileEntry.fromJson(Map<String, dynamic> j) =>
      WorkspaceFileEntry(
        name: (j['name'] ?? '').toString(),
        path: (j['path'] ?? '').toString(),
        isDir: j['is_dir'] == true,
        size: (j['size'] is num) ? (j['size'] as num).toInt() : 0,
        ext: (j['ext'] ?? '').toString(),
      );
}

class WorkspaceFileContent {
  final String path;
  final String content;
  final bool truncated;
  final bool isBinary;
  final int size;

  const WorkspaceFileContent({
    required this.path,
    required this.content,
    this.truncated = false,
    this.isBinary = false,
    this.size = 0,
  });

  factory WorkspaceFileContent.fromJson(Map<String, dynamic> j) =>
      WorkspaceFileContent(
        path: (j['path'] ?? '').toString(),
        content: (j['content'] ?? '').toString(),
        truncated: j['truncated'] == true,
        isBinary: j['is_binary'] == true,
        size: (j['size'] is num) ? (j['size'] as num).toInt() : 0,
      );
}

class GitFileDiff {
  final String path;
  final String status;
  final int added;
  final int deleted;
  final String diff;

  const GitFileDiff({
    required this.path,
    required this.status,
    required this.added,
    required this.deleted,
    required this.diff,
  });

  factory GitFileDiff.fromJson(Map<String, dynamic> j) => GitFileDiff(
        path: (j['path'] ?? '').toString(),
        status: (j['status'] ?? 'modified').toString(),
        added: (j['added'] is num) ? (j['added'] as num).toInt() : 0,
        deleted: (j['deleted'] is num) ? (j['deleted'] as num).toInt() : 0,
        diff: (j['diff'] ?? '').toString(),
      );
}

class GitReviewData {
  final bool isGitRepo;
  final String branch;
  final int totalAdded;
  final int totalDeleted;
  final List<GitFileDiff> files;

  const GitReviewData({
    this.isGitRepo = false,
    this.branch = '',
    this.totalAdded = 0,
    this.totalDeleted = 0,
    this.files = const [],
  });

  factory GitReviewData.fromJson(Map<String, dynamic> j) => GitReviewData(
        isGitRepo: j['is_git_repo'] == true,
        branch: (j['branch'] ?? '').toString(),
        totalAdded:
            (j['total_added'] is num) ? (j['total_added'] as num).toInt() : 0,
        totalDeleted: (j['total_deleted'] is num)
            ? (j['total_deleted'] as num).toInt()
            : 0,
        files: (j['files'] as List? ?? [])
            .whereType<Map<String, dynamic>>()
            .map(GitFileDiff.fromJson)
            .toList(),
      );
}

class ArtifactItem {
  final String id;
  final String title;
  final String filename;
  final String path;
  final String summary;
  final int size;
  final String updatedAt;

  const ArtifactItem({
    required this.id,
    required this.title,
    required this.filename,
    required this.path,
    this.summary = '',
    this.size = 0,
    this.updatedAt = '',
  });

  factory ArtifactItem.fromJson(Map<String, dynamic> j) => ArtifactItem(
        id: (j['id'] ?? '').toString(),
        title: (j['title'] ?? '').toString(),
        filename: (j['filename'] ?? '').toString(),
        path: (j['path'] ?? '').toString(),
        summary: (j['summary'] ?? '').toString(),
        size: (j['size'] is num) ? (j['size'] as num).toInt() : 0,
        updatedAt: (j['updated_at'] ?? '').toString(),
      );
}

class ProjectInfo {
  final String id;
  final String name;
  final String path;

  const ProjectInfo({
    required this.id,
    required this.name,
    required this.path,
  });

  factory ProjectInfo.fromJson(Map<String, dynamic> j) => ProjectInfo(
        id: (j['id'] ?? '').toString(),
        name: (j['name'] ?? '').toString(),
        path: (j['path'] ?? '').toString(),
      );
}

enum SidePanelTabKind {
  newTab,
  review,
  files,
  fileView,
  terminal,
  browser,
  artifact,
  mcpApp,
  sidecar,
}

class SidePanelTab {
  final String id;
  final SidePanelTabKind kind;
  String title;
  String? subtitle;
  String? filePath;
  String? artifactPath;
  String? url;
  McpAppTool? mcpAppTool;
  Map<String, dynamic>? mcpInitialArgs;
  Map<String, dynamic>? mcpInitialResult;
  String? sidecarId;
  String? sidecarDir;
  String? sidecarViewPath;
  bool pinned;
  bool isPreview;

  SidePanelTab({
    required this.id,
    required this.kind,
    required this.title,
    this.subtitle,
    this.filePath,
    this.artifactPath,
    this.url,
    this.mcpAppTool,
    this.mcpInitialArgs,
    this.mcpInitialResult,
    this.sidecarId,
    this.sidecarDir,
    this.sidecarViewPath,
    this.pinned = false,
    this.isPreview = false,
  });
}

class AttachedAppContext {
  final String serverKey;
  final String label;
  final String text;

  const AttachedAppContext({
    required this.serverKey,
    required this.label,
    required this.text,
  });
}
