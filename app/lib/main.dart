import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'core_client.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const AgyMobileApp());
}

class AgyMobileApp extends StatelessWidget {
  const AgyMobileApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AGY Mobile',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: const Color(0xFF4285F4),
        brightness: Brightness.dark,
      ),
      home: const HomeShell(),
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
  ToolCallItem({required this.id, required this.title, required this.status});
}

class PendingPermission {
  final dynamic rpcId;
  final String title;
  final List<PermissionOption> options;
  PendingPermission({required this.rpcId, required this.title, required this.options});
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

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
  bool _busy = false;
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
        _appendLog('ACP session started: ${evt['session_id']}');
        _refreshStatus();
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
          final idx = _messages.last.tools.indexWhere((t) => t.id == id);
          if (idx >= 0) {
            _messages.last.tools[idx].title = title;
            _messages.last.tools[idx].status = status;
          } else {
            _messages.last.tools.add(ToolCallItem(id: id, title: title, status: status));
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
      await _core.startSession(
        workspace: _wsCtrl.text.trim().isEmpty ? '/sdcard' : _wsCtrl.text.trim(),
        skipPermissions: _skipPermissions,
      );
      await _refreshStatus();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('启动失败: $e')));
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('AGY Mobile'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: '刷新状态',
            onPressed: _refreshStatus,
          ),
        ],
      ),
      body: _tab == 0 ? _buildChatTab() : _buildEnvTab(),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.chat_bubble_outline), label: '对话'),
          NavigationDestination(icon: Icon(Icons.terminal), label: 'Root 环境'),
        ],
      ),
    );
  }

  Widget _buildChatTab() {
    return Column(
      children: [
        // Top session status bar
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          color: Theme.of(context).colorScheme.surfaceContainerHighest.withOpacity(0.5),
          child: Row(
            children: [
              Icon(
                _status.sessionActive ? Icons.circle : Icons.circle_outlined,
                size: 12,
                color: _status.sessionActive ? Colors.greenAccent : Colors.orangeAccent,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _status.sessionActive
                      ? 'ACP 在线 · ${_status.workspace}'
                      : '未启动会话（请先在「Root 环境」准备好 chroot 与 agy）',
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12),
                ),
              ),
              TextButton(
                onPressed: _startSession,
                child: Text(_status.sessionActive ? '重启会话' : '启动会话'),
              ),
            ],
          ),
        ),
        // Chat list
        Expanded(
          child: _messages.isEmpty
              ? const Center(
                  child: Text(
                    '原生中文输入 · Root chroot + agy acp\n在下方输入消息即可开始',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white54),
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
        // Native Chinese IME input bar
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            child: Row(
              children: [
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

  Widget _buildMessageCard(ChatMessage m) {
    final align = m.isUser ? Alignment.centerRight : Alignment.centerLeft;
    final bg = m.isUser
        ? Theme.of(context).colorScheme.primaryContainer
        : Theme.of(context).colorScheme.surfaceContainer;
    return Align(
      alignment: align,
      child: Container(
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.9),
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
                title: const Text('思考过程', style: TextStyle(fontSize: 12, color: Colors.white70)),
                children: [
                  SelectableText(m.thought, style: const TextStyle(fontSize: 12, color: Colors.white60)),
                ],
              ),
            for (final t in m.tools)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      t.status == 'completed' ? Icons.check_circle : Icons.build_circle,
                      size: 14,
                      color: t.status == 'completed' ? Colors.greenAccent : Colors.lightBlueAccent,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text('${t.title} (${t.status})', style: const TextStyle(fontSize: 12)),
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
              MarkdownBody(data: m.text, selectable: true),
          ],
        ),
      ),
    );
  }

  Widget _buildEnvTab() {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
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
                      child: const Text('1. 下载并部署 Ubuntu 24.04 Rootfs'),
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
                      child: const Text('3. 装基础工具 (curl/git)'),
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
                if (_loginUrl != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.blue.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.blueAccent.withOpacity(0.4)),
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
                          hintText: '例如: agy --version 或 agy acp --login',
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
                    color: Colors.black54,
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
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Icon(ok ? Icons.check_circle : Icons.cancel,
              size: 16, color: ok ? Colors.greenAccent : Colors.redAccent),
          const SizedBox(width: 8),
          Text(label),
          if (detail.isNotEmpty) ...[
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                detail,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11, color: Colors.white54),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
