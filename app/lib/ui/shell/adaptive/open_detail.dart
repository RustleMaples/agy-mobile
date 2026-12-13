// One way into 对话详情 for every entry, whatever form the window gives it.

import 'package:flutter/material.dart';

import '../../../state/agy_controller.dart';
import 'adaptive_layout.dart';
import 'adaptive_scaffold.dart';
import 'detail_sheet.dart';

export '../../../state/agy_controller.dart' show AgyDetailTab;

/// Shows 对话详情:
///
/// - wide window: the panel beside the chat — shown, or folded away when
///   [toggle] and it already shows;
/// - medium window: the two-height sheet ([sheet]);
/// - phone: a page ([page]).
DetailPresentation openAdaptiveDetail(
  BuildContext context, {
  AgyDetailTab? tab,
  bool toggle = false,
  required WidgetBuilder page,
  required WidgetBuilder sheet,
}) {
  final ctrl = AgyScope.read(context);
  if (tab != null) {
    ctrl.setDetailTab(tab);
  }
  final layout = AdaptiveChrome.layoutOf(context) ??
      AdaptiveLayout.resolve(
        window: MediaQuery.sizeOf(context),
        padding: MediaQuery.paddingOf(context),
        hasSession: ctrl.status.sessionActive || ctrl.meta.sessionId.isNotEmpty,
        sidebarOpen: ctrl.sidebarOpen,
        panelOpen: ctrl.panelOpen,
      );
  final navigator = Navigator.of(context);
  switch (layout.detail) {
    case DetailPresentation.panel:
      navigator.popUntil((route) => route.isFirst);
      final fold = toggle && layout.panelShown && tab == null;
      ctrl.setPanelOpen(!fold);
      return DetailPresentation.panel;
    case DetailPresentation.page:
      navigator.push(MaterialPageRoute<void>(builder: page));
      return DetailPresentation.page;
    case DetailPresentation.sheet:
      showDetailSheet(
        context,
        builder: sheet,
        onWide: () => ctrl.setPanelOpen(true),
      );
      return DetailPresentation.sheet;
  }
}
