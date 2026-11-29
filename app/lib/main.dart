import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'core_client.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const AgyMobileApp());
}

class AgyMobileApp extends StatefulWidget {
  const AgyMobileApp({super.key});

  @override
  State<AgyMobileApp> createState() => _AgyMobileAppState();
}

class _AgyMobileAppState extends State<AgyMobileApp> {
  ThemeMode _themeMode = ThemeMode.system;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AGY Mobile',
      debugShowCheckedModeBanner: false,
      themeMode: _themeMode,
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: const Color(0xFF4285F4),
        brightness: Brightness.light,
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: const Color(0xFF4285F4),
        brightness: Brightness.dark,
      ),
      home: HomeShell(
        themeMode: _themeMode,
        onThemeChanged: (m) => setState(() => _themeMode = m),
      ),
    );
  }
}

class ChatMessage {
  final bool isUser;
  String text;
  String thought;
  final List<ToolCallItem> tools;

  ChatMessage({
    required this.isUser,
    this.text = '',
    this.thought = '',
    List<ToolCallItem>? tools,
  }) : tools = tools ?? [];
}

class ToolCallItem {
  final String id;
  String title;
  String status;
  String? detail;
  ToolCallItem({required this.id, required this.title, required this.status, this.detail});
}

class PendingPermission {
  final dynamic rpcId;
  final String title;
  final List<PermissionOption> options;
  PendingPermission({required this.rpcId, required this.title, required this.options});
}

class HomeShell extends StatefulWidget {
  final ThemeMode themeMode;
  final ValueChanged<ThemeMode> onThemeChanged;

  const HomeShell({
    super.key,
    required this.themeMode,
    required this.onThemeChanged,
  });

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  final _core = CoreClient();
  final _inputCtrl = TextEditingController();
  final _cmdCtrl = TextEditingController();
  final _authCodeCtrl = TextEditingController();
  final _wsCtrl = TextEditingController(text: '/sdcard');
  final _scrollCtrl = ScrollController();

  int _tab = 0;
  EnvStatus _status = const EnvStatus();
  SessionMeta? _meta;
  List<SessionSummary> _sessions = const [];
  List<QuotaItem> _quotas = const [];
  bool _loadingQuota = false;
  bool _showRightPane = true;
  List<PlanStep> _planSteps = const [];
  int? _ctxUsed;
  int? _ctxSize;
  String? _quotaText;
  bool _busy = false;
  bool _showSlashBar = false;
  bool _skipPermissions = false;
  String? _loginUrl;
  final List<ChatMessage> _messages = [];
  final List<String> _logs = [];
  PendingPermission? _pendingPerm;
  StreamSubscription<Map<String, dynamic>>? _sub;

  @override
  void initState() {
    super.initState();
    _initCore();
  }

  Future<void> _initCore() async {
    _sub = _core.events.listen(_onCoreEvent);
    await _core.startDaemon();
    await _refreshStatus();
    final meta = await _core.getSessionMeta();
    if (mounted && meta != null) {
      setState(() => _meta = meta);
      await _refreshSessions();
    }
    _refreshQuota();
  }

  Future<void> _refreshQuota() async {
    if (_loadingQuota) return;
    if (mounted) setState(() => _loadingQuota = true);
    try {
      final items = await _core.getQuota();
      if (mounted) setState(() => _quotas = items);
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loadingQuota = false);
    }
  }

  Future<void> _refreshSessions() async {
    try {
      final list = await _core.listSessions();
      if (mounted) setState(() => _sessions = list);
    } catch (_) {}
  }

  Future<void> _createNewConversation() async {
    final ws = _wsCtrl.text.trim().isEmpty ? '/sdcard' : _wsCtrl.text.trim();
    try {
      final meta = _status.sessionActive
          ? await _core.newSession(workspace: ws)
          : await _core.startSession(workspace: ws, skipPermissions: _skipPermissions);
      setState(() {
        _meta = meta;
        _messages.clear();
        _planSteps = const [];
        _ctxUsed = null;
        _ctxSize = null;
        _busy = false;
      });
      await _refreshStatus();
      await _refreshSessions();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('新建对话失败: $e')));
      }
    }
  }

  Future<void> _switchToSession(SessionSummary s) async {
    setState(() {
      _messages.clear();
      _planSteps = const [];
      _ctxUsed = null;
      _ctxSize = null;
      _busy = false;
    });
    try {
      if (!_status.sessionActive) {
        await _core.startSession(
          workspace: s.cwd.isEmpty ? '/sdcard' : s.cwd,
          skipPermissions: _skipPermissions,
        );
      }
      final meta = await _core.loadSession(s.sessionId, cwd: s.cwd.isEmpty ? '/sdcard' : s.cwd);
      setState(() => _meta = meta);
      await _refreshStatus();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('切换对话失败: $e')));
      }
    }
  }

  Future<void> _refreshStatus() async {
    try {
      final st = await _core.getStatus();
      if (mounted) {
        setState(() => _status = st);
      }
    } catch (e) {
      _appendLog('Status error: $e');
    }
  }

  void _appendLog(String line) {
    if (!mounted) return;
    setState(() {
      _logs.add(line);
      if (_logs.length > 400) {
        _logs.removeRange(0, _logs.length - 400);
      }
    });
  }

  void _onCoreEvent(Map<String, dynamic> evt) {
    final type = evt['type']?.toString() ?? '';
    switch (type) {
      case 'status_changed':
        if (evt['status'] is Map<String, dynamic>) {
          setState(() => _status = EnvStatus.fromJson(evt['status']));
        }
        break;
      case 'setup_log':
        _appendLog((evt['line'] ?? '').toString());
        break;
      case 'login_url':
        setState(() => _loginUrl = (evt['url'] ?? '').toString());
        break;
      case 'session_started':
        if (evt['meta'] is Map<String, dynamic>) {
          setState(() => _meta = SessionMeta.fromJson(evt['meta']));
        }
        _refreshStatus();
        _refreshSessions();
        break;
      case 'user_text_chunk':
        setState(() {
          if (_messages.isEmpty || !_messages.last.isUser) {
            _messages.add(ChatMessage(isUser: true));
          }
          _messages.last.text += (evt['text'] ?? '').toString();
        });
        _scrollToBottom();
        break;
      case 'plan_update':
        final steps = (evt['steps'] as List? ?? [])
            .whereType<Map<String, dynamic>>()
            .map(PlanStep.fromJson)
            .toList();
        setState(() => _planSteps = steps);
        break;
      case 'usage_update':
        setState(() {
          if (evt['used'] is num) _ctxUsed = (evt['used'] as num).toInt();
          if (evt['size'] is num) _ctxSize = (evt['size'] as num).toInt();
          if (evt['quota_text'] != null) _quotaText = evt['quota_text'].toString();
        });
        break;
      case 'agent_text_chunk':
        setState(() {
          if (_messages.isEmpty || _messages.last.isUser) {
            _messages.add(ChatMessage(isUser: false));
          }
          _messages.last.text += (evt['text'] ?? '').toString();
        });
        _scrollToBottom();
        break;
      case 'agent_thought_chunk':
        setState(() {
          if (_messages.isEmpty || _messages.last.isUser) {
            _messages.add(ChatMessage(isUser: false));
          }
          _messages.last.thought += (evt['text'] ?? '').toString();
        });
        break;
      case 'tool_call':
        setState(() {
          if (_messages.isEmpty || _messages.last.isUser) {
            _messages.add(ChatMessage(isUser: false));
          }
          final id = (evt['id'] ?? '').toString();
          final title = (evt['title'] ?? 'Tool').toString();
          final status = (evt['status'] ?? 'in_progress').toString();
          final rawIn = evt['raw_input'];
          final rawOut = evt['raw_output'];
          String? detail;
          if (rawIn != null || rawOut != null) {
            final buf = StringBuffer();
            if (rawIn != null) buf.writeln('Input:\n${const JsonEncoder.withIndent('  ').convert(rawIn)}');
            if (rawOut != null) buf.writeln('Output:\n${const JsonEncoder.withIndent('  ').convert(rawOut)}');
            detail = buf.toString().trim();
          }
          final idx = _messages.last.tools.indexWhere((t) => t.id == id);
          if (idx >= 0) {
            _messages.last.tools[idx].title = title;
            _messages.last.tools[idx].status = status;
            if (detail != null) _messages.last.tools[idx].detail = detail;
          } else {
            _messages.last.tools.add(ToolCallItem(id: id, title: title, status: status, detail: detail));
          }
        });
        _scrollToBottom();
        break;
      case 'permission_request':
        final opts = (evt['options'] as List? ?? [])
            .whereType<Map<String, dynamic>>()
            .map(PermissionOption.fromJson)
            .toList();
        setState(() {
          _pendingPerm = PendingPermission(
            rpcId: evt['rpc_id'],
            title: (evt['title'] ?? 'Permission requested').toString(),
            options: opts,
          );
        });
        break;
      case 'turn_complete':
        setState(() => _busy = false);
        _refreshQuota();
        break;
      case 'error':
        final msg = (evt['message'] ?? 'Unknown error').toString();
        _appendLog('[ERROR] $msg');
        setState(() => _busy = false);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
        }
        break;
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 120),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _startSession() async {
    try {
      final meta = await _core.startSession(
        workspace: _wsCtrl.text.trim().isEmpty ? '/sdcard' : _wsCtrl.text.trim(),
        skipPermissions: _skipPermissions,
      );
      setState(() {
        _meta = meta;
        _planSteps = const [];
      });
      await _refreshStatus();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('启动失败: $e')));
      }
    }
  }

  Future<void> _showModelPicker() async {
    final models = _meta?.models ?? const [];
    if (models.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请先启动会话以加载可用模型列表')),
      );
      return;
    }
    final picked = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => ListView(
        shrinkWrap: true,
        children: [
          const ListTile(
            title: Text('选择模型', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
          for (final m in models)
            ListTile(
              title: Text(m.name),
              subtitle: Text(m.id, style: const TextStyle(fontSize: 11)),
              trailing: m.id == _meta?.currentModel ? const Icon(Icons.check, color: Colors.green) : null,
              onTap: () => Navigator.pop(ctx, m.id),
            ),
        ],
      ),
    );
    if (picked != null && picked != _meta?.currentModel) {
      try {
        final updated = await _core.setModel(picked);
        setState(() => _meta = updated);
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('切换模型失败: $e')));
        }
      }
    }
  }

  Future<void> _showModePicker() async {
    final modes = _meta?.modes ?? const [];
    if (modes.isEmpty) return;
    final picked = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => ListView(
        shrinkWrap: true,
        children: [
          const ListTile(
            title: Text('执行模式', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
          for (final m in modes)
            ListTile(
              title: Text(m.name),
              subtitle: Text(m.description, style: const TextStyle(fontSize: 12)),
              trailing: m.id == _meta?.currentMode ? const Icon(Icons.check, color: Colors.green) : null,
              onTap: () => Navigator.pop(ctx, m.id),
            ),
        ],
      ),
    );
    if (picked != null && picked != _meta?.currentMode) {
      try {
        final updated = await _core.setMode(picked);
        setState(() => _meta = updated);
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('切换模式失败: $e')));
        }
      }
    }
  }

  Future<void> _send() async {
    final text = _inputCtrl.text.trim();
    if (text.isEmpty || _busy) return;
    if (!_status.sessionActive) {
      await _startSession();
      if (!_status.sessionActive) return;
    }
    _inputCtrl.clear();
    setState(() {
      _messages.add(ChatMessage(isUser: true, text: text));
      _messages.add(ChatMessage(isUser: false));
      _busy = true;
    });
    _scrollToBottom();
    try {
      await _core.sendPrompt(text);
    } catch (e) {
      setState(() => _busy = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('发送失败: $e')));
      }
    }
  }

  String _currentModelLabel() {
    final cur = _meta?.currentModel ?? '';
    if (cur.isEmpty) return '未选择模型';
    for (final m in _meta?.models ?? const []) {
      if (m.id == cur) return m.name;
    }
    return cur;
  }

  @override
  void dispose() {
    _sub?.cancel();
    _core.dispose();
    _inputCtrl.dispose();
    _cmdCtrl.dispose();
    _authCodeCtrl.dispose();
    _wsCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  String _formatResetTime(String iso) {
    if (iso.isEmpty) return '';
    try {
      final dt = DateTime.parse(iso).toLocal();
      final m = dt.month.toString().padLeft(2, '0');
      final d = dt.day.toString().padLeft(2, '0');
      final h = dt.hour.toString().padLeft(2, '0');
      final min = dt.minute.toString().padLeft(2, '0');
      return '$m-$d $h:$min 重置';
    } catch (_) {
      return iso;
    }
  }

  void _showQuotaSheet() {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (_) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
        child: SingleChildScrollView(child: _buildQuotaCard()),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    final isWide = width >= 800;
    final canShowRight = width >= 1000;

    return Scaffold(
      drawer: isWide ? null : Drawer(child: _buildSidebarContent(inDrawer: true)),
      appBar: AppBar(
        title: const Text('AGY Mobile'),
        actions: [
          if (_meta?.tierName.isNotEmpty == true)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: Chip(
                label: Text(_meta!.tierName, style: const TextStyle(fontSize: 11)),
                visualDensity: VisualDensity.compact,
              ),
            ),
          if (!canShowRight)
            IconButton(
              icon: const Icon(Icons.pie_chart_outline),
              tooltip: '查看配额 (Quota)',
              onPressed: () {
                _refreshQuota();
                _showQuotaSheet();
              },
            ),
          if (canShowRight)
            IconButton(
              icon: Icon(_showRightPane ? Icons.view_sidebar : Icons.view_sidebar_outlined),
              tooltip: _showRightPane ? '收起右侧信息栏' : '展开右侧信息栏',
              onPressed: () => setState(() => _showRightPane = !_showRightPane),
            ),
          IconButton(
            icon: const Icon(Icons.compress),
            tooltip: '压缩上下文 (/compact)',
            onPressed: () {
              if (_status.sessionActive && !_busy) {
                _inputCtrl.text = '/compact';
                _send();
              }
            },
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: '刷新状态与配额',
            onPressed: () {
              _refreshStatus();
              _refreshSessions();
              _refreshQuota();
            },
          ),
        ],
      ),
      body: isWide
          ? Row(
              children: [
                SizedBox(
                  width: 256,
                  child: Material(
                    color: Theme.of(context).colorScheme.surfaceContainerLow,
                    child: _buildSidebarContent(inDrawer: false),
                  ),
                ),
                const VerticalDivider(width: 1),
                Expanded(
                  child: _tab == 0
                      ? _buildChatTab(hideInlinePlan: canShowRight && _showRightPane)
                      : _buildEnvTab(),
                ),
                if (canShowRight && _showRightPane) ...[
                  const VerticalDivider(width: 1),
                  SizedBox(
                    width: 300,
                    child: Material(
                      color: Theme.of(context).colorScheme.surfaceContainerLow,
                      child: _buildRightAuxPane(),
                    ),
                  ),
                ],
              ],
            )
          : (_tab == 0 ? _buildChatTab(hideInlinePlan: false) : _buildEnvTab()),
      bottomNavigationBar: isWide
          ? null
          : NavigationBar(
              selectedIndex: _tab,
              onDestinationSelected: (i) => setState(() => _tab = i),
              destinations: const [
                NavigationDestination(icon: Icon(Icons.chat_bubble_outline), label: '对话'),
                NavigationDestination(icon: Icon(Icons.tune), label: '环境与设置'),
              ],
            ),
    );
  }

  Widget _buildSidebarContent({required bool inDrawer}) {
    final cs = Theme.of(context).colorScheme;
    return SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
            child: Row(
              children: [
                const Expanded(
                  child: Text('对话列表', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                ),
                IconButton(
                  icon: const Icon(Icons.refresh, size: 18),
                  tooltip: '刷新对话',
                  onPressed: _refreshSessions,
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                icon: const Icon(Icons.add, size: 18),
                label: const Text('新建对话'),
                onPressed: () {
                  if (inDrawer) Navigator.pop(context);
                  setState(() => _tab = 0);
                  _createNewConversation();
                },
              ),
            ),
          ),
          const Divider(height: 16),
          Expanded(
            child: _sessions.isEmpty
                ? Center(
                    child: Text(
                      _status.sessionActive ? '暂无历史对话' : '请先启动会话',
                      style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                    ),
                  )
                : ListView.builder(
                    itemCount: _sessions.length,
                    itemBuilder: (ctx, i) {
                      final s = _sessions[i];
                      final active = s.sessionId == _meta?.sessionId;
                      return ListTile(
                        dense: true,
                        selected: active,
                        selectedTileColor: cs.primaryContainer.withOpacity(0.35),
                        leading: Icon(active ? Icons.chat_bubble : Icons.chat_bubble_outline, size: 16),
                        title: Text(
                          s.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13),
                        ),
                        subtitle: Text(
                          '${s.cwd} · ${s.updatedAt.length >= 16 ? s.updatedAt.substring(5, 16).replaceFirst('T', ' ') : s.updatedAt}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11),
                        ),
                        onTap: () {
                          if (inDrawer) Navigator.pop(context);
                          setState(() => _tab = 0);
                          _switchToSession(s);
                        },
                      );
                    },
                  ),
          ),
          if (!inDrawer) ...[
            const Divider(height: 1),
            ListTile(
              dense: true,
              selected: _tab == 0,
              leading: const Icon(Icons.chat_bubble_outline, size: 18),
              title: const Text('对话界面'),
              onTap: () => setState(() => _tab = 0),
            ),
            ListTile(
              dense: true,
              selected: _tab == 1,
              leading: const Icon(Icons.tune, size: 18),
              title: const Text('环境与设置'),
              onTap: () => setState(() => _tab = 1),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildRightAuxPane() {
    final cs = Theme.of(context).colorScheme;
    final ctxRatio = (_ctxUsed != null && _ctxSize != null && _ctxSize! > 0)
        ? (_ctxUsed! / _ctxSize!).clamp(0.0, 1.0)
        : null;
    return ListView(
      padding: const EdgeInsets.all(10),
      children: [
        _buildQuotaCard(),
        const SizedBox(height: 10),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.checklist, size: 16),
                    SizedBox(width: 6),
                    Text('执行步骤', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                  ],
                ),
                const SizedBox(height: 8),
                if (_planSteps.isEmpty)
                  Text('当前无进行中的分步计划', style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant))
                else
                  for (final step in _planSteps)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _stepIcon(step.status),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              step.content,
                              style: TextStyle(
                                fontSize: 12,
                                decoration: step.status == 'completed' ? TextDecoration.lineThrough : null,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
              ],
            ),
          ),
        ),
        if (ctxRatio != null) ...[
          const SizedBox(height: 10),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('上下文窗口', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                  const SizedBox(height: 6),
                  LinearProgressIndicator(value: ctxRatio, minHeight: 6),
                  const SizedBox(height: 4),
                  Text(
                    '${(_ctxUsed! / 1000).toStringAsFixed(1)}k / ${(_ctxSize! / 1000).toStringAsFixed(0)}k (${(ctxRatio * 100).toStringAsFixed(0)}%)',
                    style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildQuotaCard() {
    final cs = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.pie_chart_outline, size: 16),
                const SizedBox(width: 6),
                const Expanded(
                  child: Text('配额与限额 (Quota)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                ),
                if (_loadingQuota)
                  const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                else
                  InkWell(
                    onTap: _refreshQuota,
                    child: const Icon(Icons.refresh, size: 16),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            if (_quotas.isEmpty)
              Text(
                _loadingQuota ? '正在获取配额…' : '暂无配额数据（请先完成 Google 登录并点击刷新）',
                style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
              )
            else
              for (final q in _quotas)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${q.group} · ${q.limitName.replaceAll(' Limit Remaining', '')}',
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            q.remaining,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: q.percent == null
                                  ? cs.onSurfaceVariant
                                  : (q.percent! > 0.4
                                      ? Colors.green
                                      : (q.percent! > 0.15 ? Colors.orange : Colors.red)),
                            ),
                          ),
                        ],
                      ),
                      if (q.percent != null) ...[
                        const SizedBox(height: 4),
                        LinearProgressIndicator(
                          value: q.percent,
                          minHeight: 5,
                          color: q.percent! > 0.4
                              ? Colors.green
                              : (q.percent! > 0.15 ? Colors.orange : Colors.red),
                        ),
                      ],
                      if (q.resetAt.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            _formatResetTime(q.resetAt),
                            style: TextStyle(fontSize: 10.5, color: cs.onSurfaceVariant),
                          ),
                        ),
                    ],
                  ),
                ),
          ],
        ),
      ),
    );
  }

  Widget _buildChatTab({required bool hideInlinePlan}) {
    final cs = Theme.of(context).colorScheme;
    final ctxRatio = (_ctxUsed != null && _ctxSize != null && _ctxSize! > 0)
        ? (_ctxUsed! / _ctxSize!).clamp(0.0, 1.0)
        : null;

    return Column(
      children: [
        // Top model / mode / quota bar
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          color: cs.surfaceContainerHighest.withOpacity(0.55),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    _status.sessionActive ? Icons.circle : Icons.circle_outlined,
                    size: 10,
                    color: _status.sessionActive ? Colors.green : Colors.orange,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          ActionChip(
                            avatar: const Icon(Icons.auto_awesome, size: 14),
                            label: Text(_currentModelLabel(), style: const TextStyle(fontSize: 12)),
                            visualDensity: VisualDensity.compact,
                            onPressed: _showModelPicker,
                          ),
                          const SizedBox(width: 6),
                          if (_meta != null)
                            ActionChip(
                              avatar: const Icon(Icons.shield_outlined, size: 14),
                              label: Text(_meta!.currentMode, style: const TextStyle(fontSize: 12)),
                              visualDensity: VisualDensity.compact,
                              onPressed: _showModePicker,
                            ),
                        ],
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: _startSession,
                    child: Text(_status.sessionActive ? '新会话' : '启动'),
                  ),
                ],
              ),
              if (ctxRatio != null || _quotaText != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Row(
                    children: [
                      if (ctxRatio != null) ...[
                        Text(
                          '上下文 ${(_ctxUsed! / 1000).toStringAsFixed(1)}k / ${(_ctxSize! / 1000).toStringAsFixed(0)}k (${(ctxRatio * 100).toStringAsFixed(0)}%)',
                          style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: LinearProgressIndicator(value: ctxRatio, minHeight: 4),
                        ),
                      ],
                      if (_quotaText != null)
                        Padding(
                          padding: const EdgeInsets.only(left: 8),
                          child: Text(_quotaText!, style: TextStyle(fontSize: 11, color: cs.primary)),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        // Step-by-step Plan / Checklist card (matching CLI update_steps)
        if (_planSteps.isNotEmpty && !hideInlinePlan)
          Card(
            margin: const EdgeInsets.fromLTRB(10, 8, 10, 0),
            child: ExpansionTile(
              initiallyExpanded: true,
              dense: true,
              leading: const Icon(Icons.checklist, size: 18),
              title: Text(
                '执行步骤 (${_planSteps.where((s) => s.status == 'completed').length}/${_planSteps.length})',
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
              ),
              children: [
                for (final step in _planSteps)
                  ListTile(
                    dense: true,
                    visualDensity: VisualDensity.compact,
                    leading: _stepIcon(step.status),
                    title: Text(
                      step.content,
                      style: TextStyle(
                        fontSize: 13,
                        decoration: step.status == 'completed' ? TextDecoration.lineThrough : null,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        // Chat list
        Expanded(
          child: _messages.isEmpty
              ? Center(
                  child: Text(
                    '原生中文输入 · Root chroot + agy acp\n在下方输入消息即可开始',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: cs.onSurfaceVariant),
                  ),
                )
              : ListView.builder(
                  controller: _scrollCtrl,
                  padding: const EdgeInsets.all(12),
                  itemCount: _messages.length,
                  itemBuilder: (_, i) => _buildMessageCard(_messages[i]),
                ),
        ),
        // Inline permission approval bar
        if (_pendingPerm != null)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            color: Colors.amber.withOpacity(0.15),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('权限请求: ${_pendingPerm!.title}',
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final opt in _pendingPerm!.options)
                      FilledButton.tonal(
                        onPressed: () {
                          final perm = _pendingPerm!;
                          setState(() => _pendingPerm = null);
                          _core.respondPermission(perm.rpcId, opt.optionId);
                        },
                        child: Text(opt.name),
                      ),
                    OutlinedButton(
                      onPressed: () {
                        final perm = _pendingPerm!;
                        setState(() => _pendingPerm = null);
                        _core.respondPermission(perm.rpcId, null);
                      },
                      child: const Text('拒绝'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        // Slash commands quick bar
        if (_showSlashBar)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Row(
              children: [
                for (final cmd in const ['/compact', '/plan', '/grill-me', '/goal', '/boost', '/schedule'])
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ActionChip(
                      label: Text(cmd, style: const TextStyle(fontSize: 12)),
                      visualDensity: VisualDensity.compact,
                      onPressed: () {
                        _inputCtrl.text = '$cmd ';
                        _inputCtrl.selection = TextSelection.collapsed(offset: _inputCtrl.text.length);
                        setState(() => _showSlashBar = false);
                      },
                    ),
                  ),
              ],
            ),
          ),
        // Native Chinese IME input bar
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 6, 12, 8),
            child: Row(
              children: [
                IconButton(
                  icon: Icon(_showSlashBar ? Icons.close : Icons.bolt),
                  tooltip: '斜杠命令',
                  onPressed: () => setState(() => _showSlashBar = !_showSlashBar),
                ),
                Expanded(
                  child: TextField(
                    controller: _inputCtrl,
                    minLines: 1,
                    maxLines: 5,
                    textInputAction: TextInputAction.newline,
                    decoration: const InputDecoration(
                      hintText: '输入中文指令…',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                if (_busy)
                  IconButton.filledTonal(
                    onPressed: () => _core.cancelTurn(),
                    icon: const Icon(Icons.stop),
                    tooltip: '停止',
                  )
                else
                  IconButton.filled(
                    onPressed: _send,
                    icon: const Icon(Icons.send),
                    tooltip: '发送',
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _stepIcon(String status) {
    switch (status) {
      case 'completed':
        return const Icon(Icons.check_circle, size: 18, color: Colors.green);
      case 'in_progress':
        return const SizedBox(
          width: 16,
          height: 16,
          child: CircularProgressIndicator(strokeWidth: 2),
        );
      default:
        return const Icon(Icons.radio_button_unchecked, size: 18, color: Colors.grey);
    }
  }

  Widget _buildMessageCard(ChatMessage m) {
    final cs = Theme.of(context).colorScheme;
    final align = m.isUser ? Alignment.centerRight : Alignment.centerLeft;
    final bg = m.isUser ? cs.primaryContainer : cs.surfaceContainer;
    final mdStyle = MarkdownStyleSheet.fromTheme(Theme.of(context)).copyWith(
      code: TextStyle(
        fontFamily: 'monospace',
        fontSize: 12.5,
        backgroundColor: cs.surfaceContainerHighest,
        color: cs.onSurface,
      ),
      codeblockDecoration: BoxDecoration(
        color: cs.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      blockquoteDecoration: BoxDecoration(
        border: Border(left: BorderSide(color: cs.primary, width: 3)),
        color: cs.surfaceContainerHighest.withOpacity(0.4),
      ),
    );

    return Align(
      alignment: align,
      child: Container(
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.92),
        margin: const EdgeInsets.symmetric(vertical: 6),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (m.thought.isNotEmpty)
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                dense: true,
                title: Text('思考过程', style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                children: [
                  SelectableText(
                    m.thought,
                    style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                  ),
                ],
              ),
            for (final t in m.tools)
              Container(
                margin: const EdgeInsets.only(bottom: 6),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerHighest.withOpacity(0.5),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: ExpansionTile(
                  dense: true,
                  tilePadding: const EdgeInsets.symmetric(horizontal: 8),
                  leading: Icon(
                    t.status == 'completed'
                        ? Icons.check_circle
                        : (t.status == 'failed' ? Icons.error : Icons.build_circle),
                    size: 16,
                    color: t.status == 'completed'
                        ? Colors.green
                        : (t.status == 'failed' ? Colors.red : cs.primary),
                  ),
                  title: Text('${t.title} (${t.status})', style: const TextStyle(fontSize: 12)),
                  children: [
                    if (t.detail != null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                        child: SelectableText(
                          t.detail!,
                          style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
                        ),
                      ),
                  ],
                ),
              ),
            if (m.isUser)
              SelectableText(m.text)
            else if (m.text.isEmpty && _busy)
              const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            else
              MarkdownBody(
                data: m.text,
                selectable: true,
                styleSheet: mdStyle,
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildEnvTab() {
    final cs = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('显示主题', style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                SegmentedButton<ThemeMode>(
                  segments: const [
                    ButtonSegment(value: ThemeMode.system, label: Text('跟随系统'), icon: Icon(Icons.brightness_auto, size: 16)),
                    ButtonSegment(value: ThemeMode.light, label: Text('浅色'), icon: Icon(Icons.light_mode, size: 16)),
                    ButtonSegment(value: ThemeMode.dark, label: Text('深色'), icon: Icon(Icons.dark_mode, size: 16)),
                  ],
                  selected: {widget.themeMode},
                  onSelectionChanged: (s) => widget.onThemeChanged(s.first),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('环境状态（Root 原生 chroot）', style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                _statusRow('Rust Core (:18421)', _core.coreOnline),
                _statusRow('Android Root (su -M)', _status.rootAvailable, detail: _status.rootId),
                _statusRow('ARM64 Rootfs', _status.rootfsInstalled, detail: _status.rootfsPath),
                _statusRow('Chroot 挂载 (/dev & /sdcard)', _status.chrootMounted),
                _statusRow('agy CLI', _status.agyInstalled, detail: _status.agyVersion),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('一键初始化', style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton(
                      onPressed: () => _core.bootstrapRootfs(),
                      child: const Text('1. 部署 Ubuntu 24.04'),
                    ),
                    FilledButton.tonal(
                      onPressed: () async {
                        await _core.mountChroot();
                        await _refreshStatus();
                      },
                      child: const Text('2. 挂载 Chroot'),
                    ),
                    OutlinedButton(
                      onPressed: () => _core.execInChroot(
                        'apt-get update && apt-get install -y ca-certificates curl git',
                      ),
                      child: const Text('3. 装基础工具'),
                    ),
                    OutlinedButton(
                      onPressed: () => _core.execInChroot(
                        'curl -fsSL https://antigravity.google/cli/install.sh | bash',
                      ),
                      child: const Text('4. 安装 agy CLI'),
                    ),
                    FilledButton(
                      onPressed: () async {
                        setState(() => _loginUrl = null);
                        await _core.startGoogleLogin();
                      },
                      child: const Text('5. 登录 Google'),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                const Text('CLI 快捷工具', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    ActionChip(
                      label: const Text('MCP 列表', style: TextStyle(fontSize: 12)),
                      onPressed: () => _core.execInChroot('agy mcp list'),
                    ),
                    ActionChip(
                      label: const Text('插件列表', style: TextStyle(fontSize: 12)),
                      onPressed: () => _core.execInChroot('agy plugins list'),
                    ),
                    ActionChip(
                      label: const Text('Agents', style: TextStyle(fontSize: 12)),
                      onPressed: () => _core.execInChroot('agy agents'),
                    ),
                    ActionChip(
                      label: const Text('历史对话占用', style: TextStyle(fontSize: 12)),
                      onPressed: () => _core.execInChroot('agy conversations list'),
                    ),
                  ],
                ),
                if (_loginUrl != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: cs.primaryContainer.withOpacity(0.4),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: cs.primary.withOpacity(0.4)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Expanded(
                              child: Text('Google OAuth 登录已就绪',
                                  style: TextStyle(fontWeight: FontWeight.bold)),
                            ),
                            FilledButton.tonal(
                              onPressed: () {
                                Clipboard.setData(ClipboardData(text: _loginUrl!));
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('已复制登录链接，请粘贴到浏览器打开')),
                                );
                              },
                              child: const Text('复制链接'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _authCodeCtrl,
                                decoration: const InputDecoration(
                                  hintText: '粘贴浏览器里的授权码或完整回调链接',
                                  border: OutlineInputBorder(),
                                  isDense: true,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            FilledButton(
                              onPressed: () async {
                                final code = _authCodeCtrl.text.trim();
                                if (code.isEmpty) return;
                                await _core.submitGoogleAuthCode(code);
                                _authCodeCtrl.clear();
                                setState(() => _loginUrl = null);
                              },
                              child: const Text('提交'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                TextField(
                  controller: _wsCtrl,
                  decoration: const InputDecoration(
                    labelText: '工作目录 (chroot 内路径)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('自动批准工具权限 (--dangerously-skip-permissions)'),
                  value: _skipPermissions,
                  onChanged: (v) => setState(() => _skipPermissions = v),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('在 Chroot 内执行命令', style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _cmdCtrl,
                        decoration: const InputDecoration(
                          hintText: '例如: agy --version 或 adb devices',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: () {
                        final c = _cmdCtrl.text.trim();
                        if (c.isNotEmpty) _core.execInChroot(c);
                      },
                      child: const Text('运行'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  height: 220,
                  width: double.infinity,
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: SingleChildScrollView(
                    child: SelectableText(
                      _logs.isEmpty ? '(日志输出将显示在这里)' : _logs.join('\n'),
                      style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _statusRow(String label, bool ok, {String detail = ''}) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Icon(ok ? Icons.check_circle : Icons.cancel,
              size: 16, color: ok ? Colors.green : Colors.red),
          const SizedBox(width: 8),
          Text(label),
          if (detail.isNotEmpty) ...[
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                detail,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
