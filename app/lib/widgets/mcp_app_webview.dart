import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../core_client.dart';
import '../models/plugin_models.dart';
import '../theme/prism_theme.dart';

enum McpAppSurfaceMode {
  inline,
  auxPane,
  global,
  file,
}

String _toCssHex(Color c) {
  final a = (c.a * 255).round();
  final r = (c.r * 255).round().toRadixString(16).padLeft(2, '0');
  final g = (c.g * 255).round().toRadixString(16).padLeft(2, '0');
  final b = (c.b * 255).round().toRadixString(16).padLeft(2, '0');
  if (a >= 255) return '#$r$g$b';
  final alpha = a.toRadixString(16).padLeft(2, '0');
  return '#$r$g$b$alpha';
}

const String _kAgyBridgeShim = r'''
<script>
(function() {
  if (window.__agyBridgeInstalled) return;
  window.__agyBridgeInstalled = true;
  var origPost = window.postMessage.bind(window);
  window.postMessage = function(msg, targetOrigin, transfer) {
    try {
      var isRpc = false;
      if (msg && typeof msg === 'object' && msg.jsonrpc === '2.0') {
        isRpc = true;
      } else if (typeof msg === 'string' && msg.indexOf('"jsonrpc"') !== -1) {
        isRpc = true;
      }
      if (isRpc && !(msg && msg.__agyFromHost)) {
        var payload = typeof msg === 'string' ? msg : JSON.stringify(msg);
        if (window.AgyHostBridge && window.AgyHostBridge.postMessage) {
          window.AgyHostBridge.postMessage(payload);
        }
        return;
      }
    } catch (e) {}
    return origPost(msg, targetOrigin, transfer);
  };
  window.__agyDispatchFromHost = function(rawJson) {
    try {
      var data = typeof rawJson === 'string' ? JSON.parse(rawJson) : rawJson;
      window.dispatchEvent(new MessageEvent('message', { data: data, source: window }));
    } catch (e) {}
  };
})();
</script>
''';

String _injectBridgeShim(String rawHtml) {
  if (rawHtml.contains('<head>')) {
    return rawHtml.replaceFirst('<head>', '<head>$_kAgyBridgeShim');
  }
  if (rawHtml.contains('<HEAD>')) {
    return rawHtml.replaceFirst('<HEAD>', '<HEAD>$_kAgyBridgeShim');
  }
  if (rawHtml.contains('<html>')) {
    return rawHtml.replaceFirst('<html>', '<html><head>$_kAgyBridgeShim</head>');
  }
  return '$_kAgyBridgeShim$rawHtml';
}

class McpAppWebView extends StatefulWidget {
  final CoreClient client;
  final McpAppTool tool;
  final McpAppSurfaceMode mode;
  final Map<String, dynamic>? initialArgs;
  final Map<String, dynamic>? initialResult;
  final void Function(String text, {bool startNew})? onSendMessage;
  final void Function(String label, String text)? onUpdateModelContext;
  final ValueChanged<String>? onOpenUrl;
  final ValueChanged<String>? onOpenFileUri;
  final VoidCallback? onOpenInSidePanel;

  const McpAppWebView({
    super.key,
    required this.client,
    required this.tool,
    required this.mode,
    this.initialArgs,
    this.initialResult,
    this.onSendMessage,
    this.onUpdateModelContext,
    this.onOpenUrl,
    this.onOpenFileUri,
    this.onOpenInSidePanel,
  });

  @override
  State<McpAppWebView> createState() => _McpAppWebViewState();
}

class _McpAppWebViewState extends State<McpAppWebView> {
  WebViewController? _controller;
  bool _loading = true;
  String? _error;
  bool _prefersBorder = true;
  double _inlineHeight = 220;
  Brightness? _lastSentBrightness;
  int _inFlightCalls = 0;

  @override
  void initState() {
    super.initState();
    _loadResource();
  }

  @override
  void didUpdateWidget(covariant McpAppWebView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tool.serverKey != widget.tool.serverKey ||
        oldWidget.tool.resourceUri != widget.tool.resourceUri) {
      _loadResource();
    } else if (oldWidget.initialResult != widget.initialResult &&
        widget.initialResult != null) {
      _sendToApp({
        'jsonrpc': '2.0',
        'method': 'ui/notifications/tool-result',
        'params': widget.initialResult,
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final p = PrismPalette.of(context);
    if (_lastSentBrightness != null && _lastSentBrightness != p.brightness) {
      _lastSentBrightness = p.brightness;
      _sendToApp({
        'jsonrpc': '2.0',
        'method': 'ui/notifications/host-context-changed',
        'params': _buildHostContext(p),
      });
    }
  }

  Future<void> _loadResource() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await widget.client.readMcpAppResource(
        widget.tool.serverKey,
        widget.tool.resourceUri,
      );
      if (!mounted) return;
      final ctrl = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(Colors.transparent)
        ..addJavaScriptChannel(
          'AgyHostBridge',
          onMessageReceived: (msg) => _onBridgeMessage(msg.message),
        )
        ..setNavigationDelegate(
          NavigationDelegate(
            onNavigationRequest: (req) {
              if (req.url.startsWith('http://') ||
                  req.url.startsWith('https://')) {
                widget.onOpenUrl?.call(req.url);
                return NavigationDecision.prevent;
              }
              return NavigationDecision.navigate;
            },
          ),
        );
      await ctrl.loadHtmlString(_injectBridgeShim(res.html));
      if (!mounted) return;
      setState(() {
        _controller = ctrl;
        _prefersBorder = res.prefersBorder;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  Map<String, dynamic> _buildHostContext(PrismPalette p) {
    final isDark = p.brightness == Brightness.dark;
    return {
      'theme': isDark ? 'dark' : 'light',
      'platform': 'web',
      'displayMode': 'inline',
      'locale': 'zh-CN',
      'timeZone': DateTime.now().timeZoneName,
      if (widget.mode == McpAppSurfaceMode.inline)
        'containerDimensions': {'maxHeight': 800},
      'styles': {
        'variables': {
          '--color-background-primary': _toCssHex(p.bg),
          '--color-background-secondary': _toCssHex(p.surface),
          '--color-background-tertiary': _toCssHex(p.surfaceElevated),
          '--color-background-inverse': _toCssHex(p.textPrimary),
          '--color-background-disabled': _toCssHex(p.surfaceHover),
          '--color-background-info': _toCssHex(p.accent.withAlpha(36)),
          '--color-background-danger': _toCssHex(p.danger.withAlpha(36)),
          '--color-background-success': _toCssHex(p.success.withAlpha(36)),
          '--color-background-warning': _toCssHex(p.warning.withAlpha(36)),
          '--color-text-primary': _toCssHex(p.textPrimary),
          '--color-text-secondary': _toCssHex(p.textSecondary),
          '--color-text-tertiary': _toCssHex(p.textMuted),
          '--color-text-inverse': _toCssHex(p.bg),
          '--color-text-disabled': _toCssHex(p.placeholder),
          '--color-text-info': _toCssHex(p.accent),
          '--color-text-danger': _toCssHex(p.danger),
          '--color-text-success': _toCssHex(p.success),
          '--color-text-warning': _toCssHex(p.warning),
          '--color-border-primary': _toCssHex(p.border),
          '--color-border-secondary': _toCssHex(p.borderEtched),
          '--color-border-inverse': _toCssHex(p.textPrimary),
          '--color-ring-primary': _toCssHex(p.accent),
          '--color-ring-info': _toCssHex(p.accent),
          '--color-ring-danger': _toCssHex(p.danger),
          '--color-ring-success': _toCssHex(p.success),
          '--color-ring-warning': _toCssHex(p.warning),
          '--font-sans': 'system-ui, -apple-system, sans-serif',
          '--font-mono': 'JetBrainsMono, monospace',
        },
      },
      'com.google.antigravity/resources': {'write': true},
    };
  }

  void _sendToApp(Map<String, dynamic> msg) {
    final ctrl = _controller;
    if (ctrl == null) return;
    final encoded = jsonEncode(jsonEncode(msg));
    ctrl.runJavaScript(
      'window.__agyDispatchFromHost && window.__agyDispatchFromHost($encoded);',
    );
  }

  Future<void> _onBridgeMessage(String raw) async {
    dynamic decoded;
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      return;
    }
    if (decoded is! Map) return;
    final msg = Map<String, dynamic>.from(decoded);
    final method = msg['method']?.toString();
    final id = msg['id'];
    final params = msg['params'] is Map
        ? Map<String, dynamic>.from(msg['params'] as Map)
        : <String, dynamic>{};

    if (method == null) return;

    if (method == 'ui/initialize') {
      if (!mounted) return;
      final p = PrismPalette.of(context);
      _lastSentBrightness = p.brightness;
      final isGlobal = widget.mode == McpAppSurfaceMode.global;
      if (id != null) {
        _sendToApp({
          'jsonrpc': '2.0',
          'id': id,
          'result': {
            'protocolVersion': '2026-01-26',
            'hostInfo': {'name': 'Antigravity', 'version': '4.0.0'},
            'hostCapabilities': {
              'openLinks': <String, dynamic>{},
              'serverTools': {'listChanged': false},
              'serverResources': {'listChanged': false},
              if (!isGlobal) 'message': {'text': <String, dynamic>{}},
              if (!isGlobal)
                'updateModelContext': {
                  'text': <String, dynamic>{},
                  'resourceLink': <String, dynamic>{},
                },
            },
            'hostContext': _buildHostContext(p),
          },
        });
      }
      return;
    }

    if (method == 'ui/notifications/initialized') {
      final args = widget.initialArgs ?? const <String, dynamic>{};
      _sendToApp({
        'jsonrpc': '2.0',
        'method': 'ui/notifications/tool-input',
        'params': {'arguments': args},
      });
      if (widget.initialResult != null) {
        _sendToApp({
          'jsonrpc': '2.0',
          'method': 'ui/notifications/tool-result',
          'params': widget.initialResult,
        });
      } else {
        unawaited(_runInitialToolCall(args));
      }
      return;
    }

    if (method == 'ui/notifications/size-changed') {
      if (widget.mode == McpAppSurfaceMode.inline) {
        final h = params['height'];
        if (h is num && mounted) {
          final clamped = h.toDouble().clamp(150.0, 800.0);
          if ((clamped - _inlineHeight).abs() > 2) {
            setState(() => _inlineHeight = clamped);
          }
        }
      }
      return;
    }

    if (method == 'ping') {
      if (id != null) {
        _sendToApp({'jsonrpc': '2.0', 'id': id, 'result': <String, dynamic>{}});
      }
      return;
    }

    if (method == 'ui/open-link') {
      final url = (params['url'] ?? '').toString();
      if (url.startsWith('http://') || url.startsWith('https://')) {
        widget.onOpenUrl?.call(url);
      }
      if (id != null) {
        _sendToApp({'jsonrpc': '2.0', 'id': id, 'result': <String, dynamic>{}});
      }
      return;
    }

    if (method == 'ui/message') {
      final content = params['content'] as List? ?? const [];
      final buf = StringBuffer();
      for (final block in content) {
        if (block is Map && block['text'] != null) {
          if (buf.isNotEmpty) buf.writeln();
          buf.write(block['text'].toString());
        }
      }
      final metaMsg = params['_meta'] is Map
          ? (params['_meta'] as Map)['com.google.antigravity/message']
          : null;
      final startNew = metaMsg is Map && metaMsg['target'] == 'new';
      if (buf.isNotEmpty) {
        widget.onSendMessage?.call(buf.toString(), startNew: startNew);
      }
      if (id != null) {
        _sendToApp({'jsonrpc': '2.0', 'id': id, 'result': <String, dynamic>{}});
      }
      return;
    }

    if (method == 'ui/update-model-context') {
      final content = params['content'] as List? ?? const [];
      final parts = <String>[];
      for (final block in content) {
        if (block is Map) {
          if (block['text'] != null) {
            parts.add(block['text'].toString());
          } else if (block['uri'] != null) {
            parts.add('${block['name'] ?? 'resource'}: ${block['uri']}');
          }
        }
      }
      final joined = parts.join('\n').trim();
      final label = widget.tool.title.isNotEmpty
          ? widget.tool.title
          : widget.tool.toolName;
      widget.onUpdateModelContext?.call(label, joined);
      if (id != null) {
        _sendToApp({'jsonrpc': '2.0', 'id': id, 'result': <String, dynamic>{}});
      }
      return;
    }

    if (method == 'com.google.antigravity/toggle-aux-pane') {
      if (widget.mode == McpAppSurfaceMode.global) {
        if (id != null) {
          _sendToApp({
            'jsonrpc': '2.0',
            'id': id,
            'result': {'isError': true},
          });
        }
        return;
      }
      final uri = (params['uri'] ?? '').toString();
      if (uri.isNotEmpty) {
        widget.onOpenFileUri?.call(uri);
      }
      if (id != null) {
        _sendToApp({
          'jsonrpc': '2.0',
          'id': id,
          'result': {'isError': uri.isEmpty},
        });
      }
      return;
    }

    if (method == 'tools/call' ||
        method == 'resources/read' ||
        method == 'resources/list' ||
        method == 'prompts/get' ||
        method == 'prompts/list' ||
        method == 'com.google.antigravity/resources/write') {
      if (method == 'tools/call' && _inFlightCalls >= 4) {
        if (id != null) {
          _sendToApp({
            'jsonrpc': '2.0',
            'id': id,
            'error': {'code': -32001, 'message': 'Too many concurrent calls'},
          });
        }
        return;
      }
      _inFlightCalls++;
      try {
        final result = await widget.client.callMcpAppRpc(
          widget.tool.serverKey,
          method,
          params,
        );
        if (mounted && id != null) {
          _sendToApp({'jsonrpc': '2.0', 'id': id, 'result': result});
        }
      } catch (e) {
        if (mounted && id != null) {
          _sendToApp({
            'jsonrpc': '2.0',
            'id': id,
            'error': {'code': -32000, 'message': e.toString()},
          });
        }
      } finally {
        _inFlightCalls--;
      }
      return;
    }

    if (id != null) {
      _sendToApp({
        'jsonrpc': '2.0',
        'id': id,
        'error': {'code': -32601, 'message': 'Method not found: $method'},
      });
    }
  }

  Future<void> _runInitialToolCall(Map<String, dynamic> args) async {
    try {
      final result = await widget.client.callMcpAppRpc(
        widget.tool.serverKey,
        'tools/call',
        {'name': widget.tool.toolName, 'arguments': args},
      );
      if (!mounted) return;
      _sendToApp({
        'jsonrpc': '2.0',
        'method': 'ui/notifications/tool-result',
        'params': result,
      });
    } catch (e) {
      if (!mounted) return;
      _sendToApp({
        'jsonrpc': '2.0',
        'method': 'ui/notifications/tool-result',
        'params': {
          'isError': true,
          'content': [
            {'type': 'text', 'text': e.toString()}
          ],
        },
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    final isInline = widget.mode == McpAppSurfaceMode.inline;

    final Widget body;
    if (_loading) {
      body = Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(strokeWidth: 2, color: p.accent),
              ),
              const SizedBox(width: 10),
              Text(
                '正在加载 ${widget.tool.title.isNotEmpty ? widget.tool.title : widget.tool.toolName}…',
                style: TextStyle(color: p.textSecondary, fontSize: 12.5),
              ),
            ],
          ),
        ),
      );
    } else if (_error != null) {
      body = Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '加载 MCP App 失败：$_error',
                textAlign: TextAlign.center,
                style: TextStyle(color: p.textSecondary, fontSize: 12),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _loadResource,
                icon: const Icon(Icons.refresh_rounded, size: 15),
                label: const Text('重试', style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
        ),
      );
    } else if (_controller != null) {
      body = WebViewWidget(controller: _controller!);
    } else {
      body = const SizedBox.shrink();
    }

    if (isInline) {
      return Container(
        margin: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(12),
          border: _prefersBorder ? Border.all(color: p.border) : null,
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              height: 34,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: p.surfaceElevated,
                border: Border(bottom: BorderSide(color: p.borderEtched)),
              ),
              child: Row(
                children: [
                  Icon(Icons.widgets_outlined, size: 14, color: p.accent),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '${widget.tool.title.isNotEmpty ? widget.tool.title : widget.tool.toolName}  ·  ${widget.tool.resourceUri}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'JetBrainsMono',
                        color: p.textSecondary,
                        fontSize: 11,
                      ),
                    ),
                  ),
                  if (widget.onOpenInSidePanel != null)
                    TextButton(
                      onPressed: widget.onOpenInSidePanel,
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      child: const Text('Open in side pane',
                          style: TextStyle(fontSize: 11)),
                    ),
                ],
              ),
            ),
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              height: _inlineHeight,
              child: body,
            ),
          ],
        ),
      );
    }

    return body;
  }
}

class SidecarWebView extends StatefulWidget {
  final CoreClient client;
  final String sidecarId;
  final String sidecarDir;
  final String viewPath;
  final String? sessionId;

  const SidecarWebView({
    super.key,
    required this.client,
    required this.sidecarId,
    required this.sidecarDir,
    this.viewPath = '/',
    this.sessionId,
  });

  @override
  State<SidecarWebView> createState() => _SidecarWebViewState();
}

class _SidecarWebViewState extends State<SidecarWebView> {
  WebViewController? _controller;
  bool _loading = true;
  String? _error;
  String? _url;

  @override
  void initState() {
    super.initState();
    _startAndLoad();
  }

  Future<void> _startAndLoad() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final url = await widget.client.startSidecar(
        sidecarId: widget.sidecarId,
        sidecarDir: widget.sidecarDir,
        viewPath: widget.viewPath,
        sessionId: widget.sessionId,
      );
      if (!mounted) return;
      final ctrl = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(Colors.transparent)
        ..loadRequest(Uri.parse(url));
      setState(() {
        _url = url;
        _controller = ctrl;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _installNodeInChroot() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await widget.client.runTerminalCommand(
        'apt-get update && apt-get install -y nodejs',
      );
      if (!mounted) return;
      if (!res.ok) {
        setState(() {
          _loading = false;
          _error = '安装 Node.js 失败:\n${res.output}';
        });
        return;
      }
      await _startAndLoad();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    if (_loading) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(strokeWidth: 2, color: p.accent),
            const SizedBox(height: 12),
            Text(
              '正在启动 ${widget.sidecarId} Sidecar…',
              style: TextStyle(color: p.textSecondary, fontSize: 12.5),
            ),
          ],
        ),
      );
    }
    if (_error != null) {
      final needsNode = _error!.toLowerCase().contains('node');
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.extension_off_outlined, size: 32, color: p.textMuted),
              const SizedBox(height: 10),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: TextStyle(color: p.textSecondary, fontSize: 12.5),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  OutlinedButton.icon(
                    onPressed: _startAndLoad,
                    icon: const Icon(Icons.refresh_rounded, size: 16),
                    label: const Text('重试启动'),
                  ),
                  if (needsNode)
                    ElevatedButton.icon(
                      onPressed: _installNodeInChroot,
                      icon: const Icon(Icons.download_rounded, size: 16),
                      label: const Text('一键安装 Node.js'),
                    ),
                ],
              ),
            ],
          ),
        ),
      );
    }
    return Column(
      children: [
        Container(
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: p.surface,
            border: Border(bottom: BorderSide(color: p.borderEtched)),
          ),
          child: Row(
            children: [
              Icon(Icons.bolt_rounded, size: 14, color: p.accent),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  _url ?? widget.sidecarId,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'JetBrainsMono',
                    color: p.textMuted,
                    fontSize: 11,
                  ),
                ),
              ),
              IconButton(
                onPressed: () => _controller?.reload(),
                icon: Icon(Icons.refresh_rounded, size: 15, color: p.textSecondary),
                visualDensity: VisualDensity.compact,
                tooltip: '刷新 Sidecar',
              ),
            ],
          ),
        ),
        Expanded(
          child: _controller != null
              ? WebViewWidget(controller: _controller!)
              : const SizedBox.shrink(),
        ),
      ],
    );
  }
}
