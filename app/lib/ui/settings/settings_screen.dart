// Adapted from DSH Go `settings_screen.dart` + `appearance_page.dart` + `performance_page.dart`
// onto `AgyController` + `AppPage.list` + `SettingsSection`/`Tile`/`SwitchTile`/`SegmentTile`.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../feel/feel.dart';
import '../../services/refresh_rate.dart';
import '../../state/agy_controller.dart';
import '../../theme/prism_theme.dart';
import '../../themes/accent.dart';
import '../common/brief_notice.dart';
import '../common/segmented_pill.dart';
import '../shell/page_frame.dart';
import '../theme/app_icons.dart';
import '../theme/theme.dart';
import 'settings_widgets.dart';

abstract final class _SettingsHues {
  static const appearance = 1;
  static const feel = 4;
  static const perf = 2;
  static const workspace = 5;
  static const env = 6;
}

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final TextEditingController _authCodeCtrl = TextEditingController();
  bool _envBusy = false;
  bool _logsExpanded = false;

  @override
  void dispose() {
    _authCodeCtrl.dispose();
    super.dispose();
  }

  Future<void> _runEnvAction(Future<void> Function() fn, String okMessage) async {
    if (_envBusy) return;
    setState(() => _envBusy = true);
    try {
      await fn();
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showBriefNotice(okMessage);
        await AgyScope.read(context).refreshStatus();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showBriefNotice('操作失败: $e');
      }
    } finally {
      if (mounted) setState(() => _envBusy = false);
    }
  }

  Future<void> _editWorkspace(BuildContext context, AgyController ctrl) async {
    final editCtrl = TextEditingController(text: ctrl.workspace);
    final res = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('设置默认工作区'),
        content: TextField(
          controller: editCtrl,
          decoration: const InputDecoration(
            labelText: '目录路径',
            hintText: '/sdcard/project',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, editCtrl.text.trim()),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    editCtrl.dispose();
    if (res != null && res.isNotEmpty && res != ctrl.workspace) {
      await ctrl.setWorkspace(res);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = AgyScope.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dsh = DshColors.of(context);
    final brightness = theme.brightness;
    final st = ctrl.status;

    return AppPage.list(
      title: '设置',
      children: [
        // 1. Appearance & OKLCH Theme
        SettingsSection(
          title: '外观与主题',
          children: [
            SettingsSegmentTile<ThemeMode>(
              icon: AppIcons.theme,
              tint: _SettingsHues.appearance,
              title: '主题模式',
              selected: ctrl.themeMode,
              segments: const [
                PillSegment(ThemeMode.system, '系统'),
                PillSegment(ThemeMode.light, '浅色'),
                PillSegment(ThemeMode.dark, '深色'),
              ],
              onChanged: (mode) {
                Feel.tick();
                unawaited(ThemeRevealHost.run(context, () => ctrl.setThemeMode(mode)));
              },
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('主题强调色（OKLCH 对比度守卫）', style: settingsTitleStyle(context)),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      for (final preset in AppAccent.presets)
                        _AccentSwatch(
                          preset: preset,
                          brightness: brightness,
                          selected: preset.id == ctrl.accentId,
                          onTap: () {
                            Feel.tick();
                            unawaited(ThemeRevealHost.run(context, () => ctrl.setAccentId(preset.id)));
                          },
                        ),
                    ],
                  ),
                ],
              ),
            ),
            SettingsSegmentTile<AppFont>(
              icon: AppIcons.textSize,
              tint: _SettingsHues.appearance,
              title: '界面字体',
              selected: ctrl.appFont,
              segments: const [
                PillSegment(AppFont.system, '系统'),
                PillSegment(AppFont.googleSansFlex, 'Google Sans'),
                PillSegment(AppFont.jetBrainsMono, 'Mono'),
              ],
              onChanged: (font) {
                Feel.tick();
                ctrl.setAppFont(font);
              },
            ),
            SettingsSegmentTile<String>(
              icon: AppIcons.viewConfig,
              tint: _SettingsHues.appearance,
              title: '对话排版密度',
              selected: ctrl.chatDensity,
              segments: const [
                PillSegment('compact', '紧凑'),
                PillSegment('comfortable', '标准'),
                PillSegment('spacious', '舒展'),
              ],
              onChanged: (d) {
                Feel.tick();
                ctrl.setChatDensity(d);
              },
            ),
            SettingsSwitchTile(
              icon: AppIcons.previewBackdrop,
              tint: _SettingsHues.appearance,
              title: '毛玻璃实时模糊',
              subtitle: '顶栏、底栏与抽屉使用实时高斯模糊合成',
              value: ctrl.glassBlur,
              onChanged: (v) {
                Feel.toggle(v);
                ctrl.setGlassBlur(v);
              },
            ),
            SettingsSwitchTile(
              icon: AppIcons.edgeGlow,
              tint: _SettingsHues.appearance,
              title: '灵动动效',
              subtitle: '开启流光、弹簧微交互、渐变模糊与防跳帧时钟',
              value: ctrl.fluidMotion,
              onChanged: (v) {
                Feel.toggle(v);
                ctrl.setFluidMotion(v);
              },
            ),
          ],
        ),

        // 2. DSH Go Feel Sound Effects & Haptics
        ValueListenableBuilder<FeelPrefs>(
          valueListenable: Feel.prefs,
          builder: (context, feel, _) => SettingsSection(
            title: '声音与触感（DSH Go 音效引擎）',
            children: [
              SettingsSwitchTile(
                icon: AppIcons.audio,
                tint: _SettingsHues.feel,
                title: '界面交互音效',
                subtitle: '发送、点击、完成、审批提示等细腻原声反馈',
                value: feel.sounds,
                onChanged: (v) {
                  final next = FeelPrefs(
                    haptics: feel.haptics,
                    streamHaptics: feel.streamHaptics,
                    sounds: v,
                    launchSound: feel.launchSound,
                  );
                  ctrl.setFeelPrefs(next);
                  if (v) {
                    Feel.moment(Haptic.on, Cue.toggleOn);
                  } else {
                    Feel.toggle(false);
                  }
                },
              ),
              SettingsSwitchTile(
                icon: AppIcons.whaleIsland,
                tint: _SettingsHues.feel,
                title: '启动提示音',
                subtitle: '冷启动进入主页时播放轻柔提示音（需开启界面音效）',
                value: feel.launchSound,
                onChanged: feel.sounds
                    ? (v) => ctrl.setFeelPrefs(FeelPrefs(
                          haptics: feel.haptics,
                          streamHaptics: feel.streamHaptics,
                          sounds: feel.sounds,
                          launchSound: v,
                        ))
                    : null,
              ),
              SettingsSwitchTile(
                icon: AppIcons.operate,
                tint: _SettingsHues.feel,
                title: '细腻触感反馈',
                subtitle: '按钮点按、开关切换与工具状态微震动',
                value: feel.haptics,
                onChanged: (v) {
                  ctrl.setFeelPrefs(FeelPrefs(
                    haptics: v,
                    streamHaptics: feel.streamHaptics,
                    sounds: feel.sounds,
                    launchSound: feel.launchSound,
                  ));
                  if (v) Feel.toggle(true);
                },
              ),
              SettingsSwitchTile(
                icon: AppIcons.textSpeed,
                tint: _SettingsHues.feel,
                title: '流式输出触感纹理',
                subtitle: 'AI 流式吐字、代码块与工具执行时的轻量震动节拍',
                value: feel.streamHaptics,
                onChanged: feel.haptics
                    ? (v) => ctrl.setFeelPrefs(FeelPrefs(
                          haptics: feel.haptics,
                          streamHaptics: v,
                          sounds: feel.sounds,
                          launchSound: feel.launchSound,
                        ))
                    : null,
              ),
              SettingsTile(
                icon: AppIcons.play,
                tint: _SettingsHues.feel,
                title: '试听发送音效',
                subtitle: '立即触发一次送信声效与触感预览',
                onTap: () => Feel.moment(Haptic.send, Cue.send),
              ),
            ],
          ),
        ),

        // 3. Display & Performance
        SettingsSection(
          title: '显示与性能',
          children: [
            SettingsSegmentTile<RefreshRateMode>(
              icon: AppIcons.highPower,
              tint: _SettingsHues.perf,
              title: '高刷新率调度',
              subtitle: ctrl.refreshRateMode.subtitle,
              selected: ctrl.refreshRateMode,
              segments: const [
                PillSegment(RefreshRateMode.auto, '自动'),
                PillSegment(RefreshRateMode.max, '锁定最高'),
                PillSegment(RefreshRateMode.system, '系统'),
              ],
              onChanged: (m) {
                Feel.tick();
                ctrl.setRefreshRateMode(m);
              },
            ),
            SettingsSwitchTile(
              icon: AppIcons.keepAlive,
              tint: _SettingsHues.perf,
              title: '对话时保持屏幕常亮',
              subtitle: '长任务执行期间防止锁屏中断网络或终端输出',
              value: ctrl.keepScreenAwake,
              onChanged: (v) {
                Feel.toggle(v);
                ctrl.setKeepScreenAwake(v);
              },
            ),
          ],
        ),

        // 4. Workspace & Permissions
        SettingsSection(
          title: '工作区与权限',
          children: [
            SettingsTile(
              icon: AppIcons.workspace,
              tint: _SettingsHues.workspace,
              title: '默认工作区路径',
              subtitle: ctrl.workspace,
              onTap: () => _editWorkspace(context, ctrl),
            ),
            SettingsSwitchTile(
              icon: AppIcons.autoApprove,
              tint: _SettingsHues.workspace,
              title: '自动放行全部工具调用',
              subtitle: '开启后将在新会话/重连时以 --yolo 自动授权（谨慎使用）',
              value: ctrl.skipPermissions,
              onChanged: (v) {
                Feel.toggle(v);
                ctrl.setSkipPermissions(v);
              },
            ),
          ],
        ),

        // 5. Runtime Environment, Account & Troubleshooting Fallback
        SettingsSection(
          title: 'Ubuntu 运行环境、Google 账号与诊断',
          children: [
            InfoRow(
              label: 'Root 权限',
              value: st.rootAvailable ? '已授权 (${st.rootId})' : '未检测到 su 权限',
            ),
            InfoRow(
              label: 'Ubuntu Rootfs',
              value: st.rootfsInstalled ? (st.chrootMounted ? '已挂载' : '已安装（待挂载）') : '未安装',
            ),
            InfoRow(
              label: 'agy CLI',
              value: st.agyInstalled ? (st.agyVersion.isNotEmpty ? st.agyVersion : '已安装') : '未安装',
            ),
            InfoRow(
              label: 'ACP 会话引擎',
              value: st.sessionActive ? '已自动连接并就绪' : (ctrl.startingSession ? '正在启动…' : '自动托管等待重连'),
            ),
            SettingsTile(
              icon: AppIcons.download,
              tint: _SettingsHues.env,
              title: '初始化 Ubuntu Rootfs',
              subtitle: _envBusy ? '操作进行中…' : '首次使用下载并部署 Ubuntu 环境',
              onTap: _envBusy
                  ? null
                  : () => _runEnvAction(() => ctrl.client.bootstrapRootfs(), '已开始初始化 Ubuntu Rootfs'),
            ),
            SettingsTile(
              icon: AppIcons.folderOpen,
              tint: _SettingsHues.env,
              title: '挂载 Chroot',
              onTap: _envBusy
                  ? null
                  : () => _runEnvAction(() => ctrl.client.mountChroot(), 'Chroot 挂载成功'),
            ),
            SettingsTile(
              icon: AppIcons.account,
              tint: _SettingsHues.env,
              title: 'Google OAuth 登录授权',
              subtitle: ctrl.loginUrl != null && ctrl.loginUrl!.isNotEmpty ? '点击 复制/查看 下方授权链接' : '登录以同步 Antigravity 订阅配额与模型',
              onTap: _envBusy
                  ? null
                  : () => _runEnvAction(() => ctrl.client.startGoogleLogin(), '已发起 Google OAuth 登录，请查看下方授权链接'),
            ),
            if (ctrl.loginUrl != null && ctrl.loginUrl!.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: ShapeDecoration(
                    color: colors.onSurface.withValues(alpha: 0.045),
                    shape: Squircle.border(AppShape.sm),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SelectableText(
                        ctrl.loginUrl!,
                        style: AppType.monoSmall(color: colors.primary),
                      ),
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: ctrl.loginUrl!));
                            ScaffoldMessenger.maybeOf(context)?.showBriefNotice('已复制授权链接');
                          },
                          icon: const Icon(AppIcons.copy, size: 15),
                          label: const Text('复制登录链接'),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _authCodeCtrl,
                              decoration: const InputDecoration(
                                hintText: '粘贴授权码或回调 URL',
                                isDense: true,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          FilledButton(
                            onPressed: _envBusy
                                ? null
                                : () => _runEnvAction(() async {
                                      final code = _authCodeCtrl.text.trim();
                                      if (code.isEmpty) throw Exception('请输入授权码');
                                      await ctrl.client.submitGoogleAuthCode(code);
                                      _authCodeCtrl.clear();
                                    }, '已提交授权码'),
                            child: const Text('提交'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            SettingsTile(
              icon: AppIcons.restart,
              tint: _SettingsHues.env,
              title: '重载 / 重启 ACP 会话（故障兜底）',
              subtitle: '正常情况下系统已全自动拉起；异常卡死时可手动重连',
              onTap: _envBusy
                  ? null
                  : () => _runEnvAction(() => ctrl.startAcpSession(), '已重连 ACP 会话'),
            ),
            SettingsTile(
              icon: AppIcons.fullLog,
              tint: _SettingsHues.env,
              title: 'agy-core 运行日志',
              value: '${ctrl.logs.length} 行',
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (ctrl.logs.isNotEmpty)
                    IconButton(
                      icon: Icon(AppIcons.copy, size: 17, color: dsh.textTertiary),
                      tooltip: '复制全部日志',
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: ctrl.logs.join('\n')));
                        ScaffoldMessenger.maybeOf(context)?.showBriefNotice('已复制全部日志');
                      },
                    ),
                  AnimatedRotation(
                    turns: _logsExpanded ? 0.5 : 0.0,
                    duration: AppMotion.of(context, AppMotion.quick),
                    child: Icon(AppIcons.collapse, size: 18, color: dsh.textTertiary),
                  ),
                ],
              ),
              onTap: () => setState(() => _logsExpanded = !_logsExpanded),
            ),
            if (_logsExpanded)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                child: Container(
                  height: 220,
                  padding: const EdgeInsets.all(10),
                  decoration: ShapeDecoration(
                    color: dsh.codeWellBg,
                    shape: Squircle.border(
                      AppShape.sm,
                      side: BorderSide(color: dsh.codeWellBorder, width: 0.5),
                    ),
                  ),
                  child: ctrl.logs.isEmpty
                      ? Center(
                          child: Text(
                            '暂无日志',
                            style: theme.textTheme.bodySmall?.copyWith(color: dsh.textTertiary),
                          ),
                        )
                      : ListView.builder(
                          itemCount: ctrl.logs.length,
                          itemBuilder: (ctx, i) {
                            final line = ctrl.logs[ctrl.logs.length - 1 - i];
                            return Text(
                              line,
                              style: AppType.monoSmall(color: dsh.codeWellFg),
                            );
                          },
                        ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _AccentSwatch extends StatelessWidget {
  const _AccentSwatch({
    required this.preset,
    required this.brightness,
    required this.selected,
    required this.onTap,
  });

  final AppAccent preset;
  final Brightness brightness;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final seed = preset.seedFor(brightness);
    final scheme = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedContainer(
            duration: AppMotion.of(context, AppMotion.quick),
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: seed,
              shape: BoxShape.circle,
              border: Border.all(
                color: selected ? scheme.onSurface : Colors.transparent,
                width: 2.2,
              ),
              boxShadow: selected
                  ? [
                      BoxShadow(
                        color: seed.withValues(alpha: 0.35),
                        blurRadius: 8,
                        spreadRadius: 1,
                      ),
                    ]
                  : null,
            ),
            child: selected
                ? Icon(
                    AppIcons.selected,
                    size: 17,
                    color: ThemeData.estimateBrightnessForColor(seed) == Brightness.dark
                        ? Colors.white
                        : Colors.black,
                  )
                : null,
          ),
          const SizedBox(height: 4),
          Text(
            preset.label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  fontSize: 10.5,
                  color: selected ? scheme.onSurface : DshColors.of(context).textTertiary,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                ),
          ),
        ],
      ),
    );
  }
}
