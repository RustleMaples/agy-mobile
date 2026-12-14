// Adapted from DSH Go `chat_screen.dart` ("content scrolls under glass" stack)
// onto `AgyController` + `AgyScope` + Antigravity Workspace & ACP state.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../feel/feel.dart';
import '../../l10n/l10n.dart';
import '../../state/agy_controller.dart';
import '../common/fluid_bits.dart';
import '../common/status_dot.dart';
import '../shell/detail_panel.dart';
import '../theme/app_icons.dart';
import '../theme/theme.dart';
import 'chat_header.dart';
import 'chat_list.dart';
import 'composer.dart';
import 'composer_toast.dart';
import 'dock/chat_dock.dart';
import 'empty_actions.dart';
import 'empty_state.dart';
import 'model_sheet.dart';
import 'slash_palette.dart';
import 'usage_sheet.dart';
import 'widgets/approval_card.dart';
import 'widgets/attachments.dart';
import 'widgets/plus_panel.dart';
import 'widgets/quote_chip.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({
    super.key,
    this.onOpenDrawer,
    this.onOpenSettings,
    this.onOpenCommandPalette,
  });

  final VoidCallback? onOpenDrawer;
  final VoidCallback? onOpenSettings;
  final VoidCallback? onOpenCommandPalette;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final ValueNotifier<double> _dockHeight = ValueNotifier<double>(120);
  final ValueNotifier<double> _scrolledUnder = ValueNotifier<double>(0);
  bool _fullscreen = false;
  AgyController? _ctrl;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final ctrl = AgyScope.of(context);
    if (!identical(_ctrl, ctrl)) {
      _ctrl?.notice.removeListener(_onNoticeChanged);
      _ctrl = ctrl;
      ctrl.notice.addListener(_onNoticeChanged);
    }
  }

  void _onNoticeChanged() {
    final n = _ctrl?.notice.value;
    if (!mounted || n == null) return;
    showComposerToast(context, n.text, composerHeight: _dockHeight.value);
  }

  @override
  void dispose() {
    _ctrl?.notice.removeListener(_onNoticeChanged);
    _dockHeight.dispose();
    _scrolledUnder.dispose();
    super.dispose();
  }

  void _openModels(BuildContext context) {
    Feel.tap();
    showModelSheet(context);
  }

  void _openUsage(BuildContext context) {
    Feel.tap();
    showUsageSheet(context);
  }

  void _openDetail(BuildContext context) {
    Feel.tap();
    openAgyDetail(context);
  }

  void _handleContentInserted(KeyboardInsertedContent content) {
    final ctrl = _ctrl ?? AgyScope.maybeRead(context);
    if (ctrl == null) return;
    final data = content.data;
    if (data == null || data.isEmpty) {
      ctrl.showToast('无法读取剪贴板图片');
      return;
    }
    ctrl.addPastedImage(data, mimeType: content.mimeType, uri: content.uri);
  }

  HeaderStatus _resolveStatus(AgyController ctrl) {
    if (ctrl.isStreaming) {
      return HeaderStatus(StatusTone.busy, ctrl.activePhaseLabel);
    }
    if (ctrl.stopping) {
      return const HeaderStatus(StatusTone.busy, '正在停止…');
    }
    if (!ctrl.status.rootfsInstalled || !ctrl.status.agyInstalled) {
      return const HeaderStatus(StatusTone.warn, '需要初始化运行环境');
    }
    if (!ctrl.status.sessionActive) {
      return const HeaderStatus(StatusTone.busy, '正在连接 ACP…');
    }
    if (ctrl.loginUrl != null) {
      return const HeaderStatus(StatusTone.warn, '等待登录授权');
    }
    return HeaderStatus(StatusTone.ok, ctrl.shortWorkspaceName());
  }

  String? _resolveDetail(AgyController ctrl) {
    if (ctrl.isStreaming) {
      final live = ctrl.currentLiveTokPerSec();
      if (live != null && live > 0) {
        return '${live.toStringAsFixed(1)} tok/s';
      }
      return null;
    }
    if (ctrl.lastCacheHitRate != null) {
      return '缓存 ${(ctrl.lastCacheHitRate! * 100).clamp(0.0, 100.0).toStringAsFixed(0)}%';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = AgyScope.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final headerHeight = ChatHeader.heightOf(context);
    final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
    final composerMaxLines = Composer.linesFor(context);
    final (maxProseWidth, _) = ctrl.densityMetrics();

    final hasMessages = ctrl.messages.isNotEmpty;
    final envReady = ctrl.status.rootfsInstalled && ctrl.status.agyInstalled;
    final headerStatus = _resolveStatus(ctrl);
    final headerDetail = _resolveDetail(ctrl);

    final modes = ctrl.meta.modes;
    final currentMode = modes.where((m) => m.id == ctrl.meta.currentMode).firstOrNull;
    final modeLabel = currentMode?.name ?? (ctrl.meta.currentMode.isNotEmpty ? ctrl.meta.currentMode : '模式');

    final Widget? quoteTrayChild = ctrl.quotedText != null
        ? QuoteChip(
            key: ValueKey('quote-${ctrl.quotedText.hashCode}'),
            quote: ctrl.quotedText!,
            onRemove: ctrl.clearQuote,
          )
        : null;
    final Widget? attachTrayChild =
        (ctrl.attachments.isNotEmpty || ctrl.attachedAppContexts.isNotEmpty)
            ? ComposerTray(
                attachments: ctrl.attachments,
                appContexts: ctrl.attachedAppContexts,
                onRemoveAttachment: ctrl.removeAttachmentAt,
                onRemoveAppContext: ctrl.removeAppContextAt,
              )
            : null;
    final Widget? tray = (quoteTrayChild == null && attachTrayChild == null)
        ? null
        : ComposerTrayStack(
            quote: quoteTrayChild,
            attachments: attachTrayChild,
          );

    final Widget? idleFooter = (ctrl.usageSize != null || modes.isNotEmpty)
        ? Row(
            children: [
              if (ctrl.usageSize != null) ...[
                ContextRing(
                  fraction: ctrl.contextFraction ?? 0.0,
                  onTap: () => _openUsage(context),
                ),
                const SizedBox(width: 8),
              ],
              if (modes.isNotEmpty)
                InkWell(
                  onTap: () => _openModels(context),
                  borderRadius: BorderRadius.circular(14),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(AppIcons.modes, size: 14, color: DshColors.of(context).textTertiary),
                        const SizedBox(width: 4),
                        Text(
                          modeLabel,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              const Spacer(),
              IconButton(
                icon: Icon(
                  _fullscreen ? AppIcons.collapse : AppIcons.fullscreen,
                  size: 18,
                  color: DshColors.of(context).textTertiary,
                ),
                tooltip: _fullscreen ? '退出全屏编辑' : '全屏编辑',
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints.tightFor(width: 30, height: 30),
                padding: EdgeInsets.zero,
                onPressed: () {
                  Feel.tick();
                  setState(() => _fullscreen = !_fullscreen);
                },
              ),
            ],
          )
        : null;

    final ChatIdleAction? idleAction = !envReady
        ? ChatIdleAction(
            message: '需要先安装或启动 Antigravity Ubuntu 运行环境',
            label: widget.onOpenSettings != null ? '前往环境设置' : '初始化运行环境',
            onTap: widget.onOpenSettings ?? () => ctrl.startAcpSession(),
          )
        : (ctrl.loginUrl != null
            ? ChatIdleAction(
                message: '需要登录您的 Google 账号完成授权',
                label: '打开授权链接',
                onTap: () => ctrl.handleUriLink(ctrl.loginUrl!),
              )
            : null);

    return AppBackdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        resizeToAvoidBottomInset: true,
        body: Stack(
          fit: StackFit.expand,
          children: [
          if (hasMessages)
            ValueListenableBuilder<double>(
              valueListenable: _dockHeight,
              builder: (context, dockH, _) => ChatList(
                topInset: headerHeight,
                bottomInset: dockH,
                onScrolledUnder: _scrolledUnder,
                onOpenUsage: () => _openUsage(context),
              ),
            )
          else
            ValueListenableBuilder<double>(
              valueListenable: _dockHeight,
              builder: (context, dockH, _) => Padding(
                padding: EdgeInsets.only(top: headerHeight, bottom: dockH),
                child: LayoutBuilder(
                  builder: (context, constraints) => SingleChildScrollView(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minHeight: constraints.maxHeight),
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                          child: ChatEmptyState(
                            connected: envReady,
                            connecting: envReady && !ctrl.status.sessionActive,
                            starting: envReady && !ctrl.status.sessionActive,
                            idle: idleAction,
                            workspace: ctrl.shortWorkspaceName(),
                            onWorkspace: widget.onOpenSettings,
                            suggestions: defaultSuggestions,
                            tips: defaultTips(),
                            onSuggestion: (s) {
                              Feel.tap();
                              ctrl.promptCtrl.text = s.prompt;
                              ctrl.promptCtrl.selection = TextSelection.fromPosition(
                                TextPosition(offset: ctrl.promptCtrl.text.length),
                              );
                              ctrl.promptFocus.requestFocus();
                            },
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          if (hasMessages)
            ValueListenableBuilder<double>(
              valueListenable: _dockHeight,
              builder: (context, dockH, _) => ValueListenableBuilder<bool>(
                valueListenable: ctrl.showScrollToBottom,
                builder: (context, visible, _) => ChatJumpToBottomButton(
                  visible: visible,
                  bottomOffset: dockH + 10,
                  onTap: () => ctrl.scrollToBottom(animate: true),
                ),
              ),
            ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: ChatHeader(
            title: ctrl.resolveHeaderTitle(),
            status: headerStatus,
            detail: headerDetail,
            trailing: ModelChip(
              onTap: () => _openModels(context),
            ),
            onOpenDrawer: widget.onOpenDrawer,
            onTitleTap: hasMessages ? () => _openDetail(context) : null,
            onNewChat: hasMessages ? () => unawaited(ctrl.newConversation()) : null,
            scrolledUnder: hasMessages ? _scrolledUnder : null,
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: BackdropVeil(
                  solidHeight: _dockHeight,
                  progressiveBlur: AppMotion.progressiveBlur(context),
                ),
              ),
              _MeasureHeight(
                onChange: (h) {
                  if ((h - _dockHeight.value).abs() > 0.5) {
                    _dockHeight.value = h;
                  }
                },
                child: SafeArea(
                  top: false,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: maxProseWidth),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (ctrl.pendingPermission case final perm?)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: ApprovalCard(permission: perm),
                              ),
                            const ChatDock(),
                            const SlashPalette(),
                            Composer(
                              controller: ctrl.promptCtrl,
                              focusNode: ctrl.promptFocus,
                              fullscreen: _fullscreen,
                              onFullscreenChanged: (v) => setState(() => _fullscreen = v),
                              keyboardInset: keyboardInset,
                              maxLines: composerMaxLines,
                              onContentInserted: _handleContentInserted,
                              connected: envReady,
                              running: ctrl.isStreaming,
                              stopping: ctrl.stopping,
                              sessionReady: ctrl.status.sessionActive || envReady,
                              hasAttachments: ctrl.attachments.isNotEmpty ||
                                  ctrl.attachedAppContexts.isNotEmpty ||
                                  ctrl.quotedText != null,
                              sendSound: false,
                              placeholder: ctrl.isStreaming ? '继续输入，自动排队并在本轮结束后发送…' : '向 Antigravity 提问…',
                              leading: AttachButton(
                                onPressed: () => showPlusPanel(
                                  context,
                                  onOpenCommandPalette: widget.onOpenCommandPalette,
                                  onOpenSettings: widget.onOpenSettings,
                                ),
                                onExpand: () => setState(() => _fullscreen = true),
                              ),
                              tray: tray,
                              footer: idleFooter,
                              onSend: () {
                                if (ctrl.isStreaming) {
                                  ctrl.queuePrompt();
                                } else {
                                  unawaited(
                                    ctrl.sendPrompt(
                                      null,
                                      () => _openUsage(context),
                                      () => _openModels(context),
                                    ),
                                  );
                                }
                              },
                              onStop: ctrl.cancelTurn,
                              onSendOptions: ctrl.isStreaming ? ctrl.queuePrompt : null,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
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
}

class _MeasureHeight extends SingleChildRenderObjectWidget {
  const _MeasureHeight({required this.onChange, required super.child});

  final ValueChanged<double> onChange;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderMeasureHeight(onChange);

  @override
  void updateRenderObject(BuildContext context, _RenderMeasureHeight renderObject) {
    renderObject.onChange = onChange;
  }
}

class _RenderMeasureHeight extends RenderProxyBox {
  _RenderMeasureHeight(this.onChange);

  ValueChanged<double> onChange;
  double? _lastHeight;

  @override
  void performLayout() {
    super.performLayout();
    final h = size.height;
    if (_lastHeight != h) {
      _lastHeight = h;
      WidgetsBinding.instance.addPostFrameCallback((_) => onChange(h));
    }
  }
}
