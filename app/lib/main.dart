import 'dart:async';
import 'dart:io' show Platform;
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/material.dart';

import 'feel/feel.dart';
import 'l10n/gen/app_localizations.dart';
import 'l10n/l10n.dart';
import 'state/agy_controller.dart';
import 'theme/prism_theme.dart';
import 'ui/common/keyboard_motion.dart';
import 'ui/common/side_insets.dart';
import 'ui/shell/home_shell.dart';
import 'ui/theme/frame_clock.dart';
import 'ui/theme/sheet_recede.dart';
import 'ui/theme/theme.dart';

Future<void> main() async {
  SteadyFrameBinding();

  final previousFlutterError = FlutterError.onError;
  FlutterError.onError = (details) {
    debugPrint('[FlutterError] ${details.exceptionAsString()}');
    previousFlutterError?.call(details);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    debugPrint('[PlatformError] $error\n$stack');
    return true;
  };

  await Feel.load(deferRest: true);

  final controller = AgyController();
  unawaited(controller.init());

  runApp(AgyApp(controller: controller));
}

class AgyApp extends StatefulWidget {
  const AgyApp({super.key, required this.controller});

  final AgyController controller;

  @override
  State<AgyApp> createState() => _AgyAppState();
}

class _AgyAppState extends State<AgyApp> with WidgetsBindingObserver {
  Locale? _lastLocale;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(Feel.loadRestSounds());
      if (Feel.prefs.value.sounds && Feel.prefs.value.launchSound) {
        Feel.cue(Cue.launch);
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.controller.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.inactive) {
      widget.controller.setAppPaused(true);
    } else if (state == AppLifecycleState.resumed) {
      widget.controller.setAppPaused(false);
      unawaited(widget.controller.onAppResumed());
    }
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    return AgyScope(
      controller: ctrl,
      child: Builder(
        builder: (context) {
          final scoped = AgyScope.of(context);
          FrameClock.instance.enabled = scoped.fluidMotion;

          final resolvedLocale = AppLocale.resolve(
            null,
            WidgetsBinding.instance.platformDispatcher.locales,
          );
          if (resolvedLocale != _lastLocale) {
            _lastLocale = resolvedLocale;
            AppLocale.use(resolvedLocale);
          }

          final font = scoped.appFont.fontFamily;
          final lightTheme = buildLightTheme(
            accent: scoped.accent,
            glassBlur: scoped.glassBlur,
            fluid: scoped.fluidMotion,
            fontFamily: font,
          );
          final darkTheme = buildDarkTheme(
            accent: scoped.accent,
            glassBlur: scoped.glassBlur,
            fluid: scoped.fluidMotion,
            fontFamily: font,
          );

          return ThemeRevealHost(
            child: AppMotionScope(
              fluid: scoped.fluidMotion,
              progressiveBlur: scoped.fluidMotion && scoped.glassBlur,
              textShimmer: scoped.fluidMotion,
              textScramble: scoped.fluidMotion,
              dynamicToolbar: scoped.fluidMotion,
              child: MaterialApp(
                title: 'Antigravity Mobile',
                debugShowCheckedModeBanner: false,
                locale: resolvedLocale,
                supportedLocales: L10n.supportedLocales,
                localizationsDelegates: L10n.localizationsDelegates,
                themeMode: scoped.themeMode,
                theme: lightTheme,
                darkTheme: darkTheme,
                builder: (context, child) {
                  AppLocale.use(Localizations.localeOf(context));
                  final content = MirroredSideInsets(
                    child: SheetRecedePage(
                      child: child ?? const SizedBox.shrink(),
                    ),
                  );
                  return Platform.operatingSystem == 'ohos'
                      ? EasedKeyboardInset(child: content)
                      : content;
                },
                home: const HomeShell(),
              ),
            ),
          );
        },
      ),
    );
  }
}
