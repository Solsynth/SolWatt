import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart' as mui;
import 'package:solar_network_sdk/solar_network_sdk.dart';

import 'package:solwatt/core/config.dart';
import 'package:solwatt/core/desktop_multiview.dart';
import 'package:solwatt/core/desktop_window_scope.dart';
import 'package:solwatt/core/multiview/multiview.dart' as mvd;
import 'package:solwatt/core/widgets/content/cloud_file_lightbox.dart';
import 'package:solwatt/core/widgets/content/file_detail_window.dart';
import 'package:solwatt/theme.dart';

/// Opens the media gallery in its own native window.
///
/// The window is independent from the app window, which lets a photo strip stay
/// visible while the user keeps browsing the Drive, mail, or a board. It is
/// frameless: the gallery's own floating chrome doubles as the window chrome,
/// so the media extends all the way to the window edges.
Future<int> openCloudFileLightboxWindow({
  required List<IDisplayableCloudFile> items,
  int initialIndex = 0,
  String? workspaceId,
}) async {
  if (!multiViewDesktopEnabled || !isMultiViewDesktopSupported) return -1;
  if (items.isEmpty) return -1;

  final initial = initialIndex.clamp(0, items.length - 1);
  final title = items[initial].name;
  return mvd.openWindow(
    (context, viewId) => SecondaryWindowScope(
      viewId: viewId,
      child: CloudFileLightboxWindow(
        items: items,
        initialIndex: initial,
        workspaceId: workspaceId,
      ),
    ),
    options: mvd.WindowOptions(
      size: const Size(960, 720),
      minimumSize: const Size(480, 360),
      title: title.isEmpty ? 'preview'.tr() : title,
      backgroundColor: Colors.black,
      titleBarStyle: mvd.TitleBarStyle.hidden,
      windowButtonVisibility: false,
    ),
  );
}

/// Hosts [CloudFileLightbox] in a secondary native window: its own
/// localization scope, theme, and a frameless body whose floating chrome is
/// the window chrome.
class CloudFileLightboxWindow extends HookConsumerWidget {
  final List<IDisplayableCloudFile> items;
  final int initialIndex;
  final String? workspaceId;

  const CloudFileLightboxWindow({
    super.key,
    required this.items,
    this.initialIndex = 0,
    this.workspaceId,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(appThemeModeProvider);
    final accentSeed = Color(
      ref.watch(appAccentColorProvider) ?? kSolWattSeedColor.toARGB32(),
    );

    return EasyLocalization(
      supportedLocales: const [Locale('en', 'US'), Locale('zh', 'CN')],
      path: 'assets/i18n',
      fallbackLocale: const Locale('en', 'US'),
      useFallbackTranslations: true,
      child: Builder(
        builder: (context) => MaterialApp(
          title: 'preview'.tr(),
          debugShowCheckedModeBanner: false,
          theme: createSolWattTheme(Brightness.light, seedColor: accentSeed),
          darkTheme: createSolWattTheme(Brightness.dark, seedColor: accentSeed),
          themeMode: themeMode,
          supportedLocales: context.supportedLocales,
          locale: context.locale,
          localizationsDelegates: [
            ...context.localizationDelegates,
            ...mui.GlobalMaterialLocalizations.delegates,
          ],
          builder: (context, child) => mui.Theme(
            data: createSolWattForkTheme(Theme.of(context), accentSeed),
            child: Material(
              color: Colors.black,
              child: _FramelessWindowFrame(
                child: child ?? const SizedBox.shrink(),
              ),
            ),
          ),
          home: Builder(
            builder: (context) => CloudFileLightbox(
              items: items,
              initialIndex: initialIndex,
              workspaceId: workspaceId,
              onClose: () => mvd.MultiViewDesktop.of(context).closeWindow(),
              onOpenDetail: (item) {
                openFileDetailWindow(id: item.id);
                mvd.MultiViewDesktop.of(context).closeWindow();
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// Frameless window around the gallery.
///
/// The native frame is hidden so the gallery's scrim and floating controls are
/// the window chrome. Native resize handles are gone with the frame, so edge
/// strips restore resizing.
class _FramelessWindowFrame extends StatelessWidget {
  final Widget child;

  const _FramelessWindowFrame({required this.child});

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        child,
        _resizeStrip(
          edge: mvd.ResizeEdge.right,
          cursor: SystemMouseCursors.resizeLeftRight,
          right: 0,
          top: 0,
          bottom: 16,
          width: 6,
        ),
        _resizeStrip(
          edge: mvd.ResizeEdge.left,
          cursor: SystemMouseCursors.resizeLeftRight,
          left: 0,
          top: 0,
          bottom: 16,
          width: 6,
        ),
        _resizeStrip(
          edge: mvd.ResizeEdge.bottom,
          cursor: SystemMouseCursors.resizeUpDown,
          left: 0,
          right: 16,
          bottom: 0,
          height: 6,
        ),
        _resizeStrip(
          edge: mvd.ResizeEdge.bottomRight,
          cursor: SystemMouseCursors.resizeUpLeftDownRight,
          right: 0,
          bottom: 0,
          width: 16,
          height: 16,
        ),
      ],
    );
  }

  Widget _resizeStrip({
    required mvd.ResizeEdge edge,
    required MouseCursor cursor,
    double? left,
    double? top,
    double? right,
    double? bottom,
    double? width,
    double? height,
  }) {
    return Positioned(
      left: left,
      top: top,
      right: right,
      bottom: bottom,
      width: width,
      height: height,
      child: mvd.DragToResizeArea(
        resizeEdge: edge,
        child: MouseRegion(cursor: cursor, child: const SizedBox.expand()),
      ),
    );
  }
}
