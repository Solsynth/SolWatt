import 'package:auto_route/auto_route.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:island_editor/island_editor.dart'
    show IslandEditorLocalizations;
import 'package:material_ui/material_ui.dart' as mui;

import 'package:solwatt/core/config.dart';
import 'package:solwatt/core/desktop_multiview.dart';
import 'package:solwatt/core/desktop_window_scope.dart';
import 'package:solwatt/core/multiview/multiview.dart' as mvd;
import 'package:solwatt/drive/file_permissions.dart' show driveFileInfoProvider;
import 'package:solwatt/drive/files/file_detail.dart';
import 'package:solwatt/route.dart';
import 'package:solwatt/shared/widgets/window_frame.dart';
import 'package:solwatt/theme.dart';

/// Opens the file detail page in its own native window.
Future<int> openFileDetailWindow({required String id, String? heroTag}) async {
  if (!multiViewDesktopEnabled || !isMultiViewDesktopSupported) return -1;

  return mvd.openWindow(
    (context, viewId) => SecondaryWindowScope(
      viewId: viewId,
      child: FileDetailWindow(fileId: id, heroTag: heroTag, viewId: viewId),
    ),
    options: mvd.WindowOptions(
      size: const Size(920, 720),
      minimumSize: const Size(520, 420),
      title: 'fileInfoTitle'.tr(),
      backgroundColor: Colors.transparent,
      titleBarStyle: mvd.TitleBarStyle.hidden,
      windowButtonVisibility: true,
    ),
  );
}

/// Opens the file detail page the desktop way: its own window when native
/// windows are available, an in-app route everywhere else.
void openFileDetail(
  BuildContext context, {
  required String id,
  String? heroTag,
}) {
  if (multiViewDesktopEnabled && isMultiViewDesktopSupported) {
    openFileDetailWindow(id: id, heroTag: heroTag);
    return;
  }

  final route = FileDetailRoute(id: id, heroTag: heroTag);
  final router = StackRouterScope.of(context)?.controller;
  if (router != null) {
    router.push(route);
    return;
  }
  ProviderScope.containerOf(
    context,
    listen: false,
  ).read(routerProvider).push(route);
}

/// Hosts [FileDetailScreen] in a secondary native window: its own localization
/// scope, its own theme, and a custom title bar because the native frame is
/// hidden.
class FileDetailWindow extends HookConsumerWidget {
  final String fileId;
  final String? heroTag;
  final int? viewId;

  const FileDetailWindow({
    super.key,
    required this.fileId,
    this.heroTag,
    this.viewId,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(appThemeModeProvider);
    final accentSeed = Color(
      ref.watch(appAccentColorProvider) ?? kSolWattSeedColor.toARGB32(),
    );
    final title =
        ref.watch(driveFileInfoProvider(fileId)).value?.name ??
        'fileInfoTitle'.tr();

    useEffect(() {
      final id = viewId;
      if (!multiViewDesktopEnabled || id == null) return null;
      try {
        mvd.MultiViewDesktop.fromId(id).setTitle(title);
      } catch (_) {
        // The window may already be closing; the title is cosmetic.
      }
      return null;
    }, [title, viewId]);

    return EasyLocalization(
      supportedLocales: const [Locale('en', 'US'), Locale('zh', 'CN')],
      path: 'assets/i18n',
      fallbackLocale: const Locale('en', 'US'),
      useFallbackTranslations: true,
      child: Builder(
        builder: (context) => MaterialApp(
          title: title,
          debugShowCheckedModeBanner: false,
          theme: createSolWattTheme(Brightness.light, seedColor: accentSeed),
          darkTheme: createSolWattTheme(Brightness.dark, seedColor: accentSeed),
          themeMode: themeMode,
          supportedLocales: context.supportedLocales,
          locale: context.locale,
          localizationsDelegates: [
            ...context.localizationDelegates,
            ...mui.GlobalMaterialLocalizations.delegates,
            IslandEditorLocalizations.delegate,
          ],
          builder: (context, child) {
            final theme = Theme.of(context);
            final surface = theme.colorScheme.surface;
            // The page draws a transparent app bar so the media stage shows
            // through. In its own window there is no app background behind it,
            // so paint the window surface here or the desktop shows through.
            return mui.Theme(
              data: createSolWattForkTheme(theme, accentSeed),
              child: Material(
                color: surface,
                child: Column(
                  children: [
                    SecondaryWindowTitleBar(
                      title: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: theme.colorScheme.onSurface,
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    Expanded(child: child ?? const SizedBox.shrink()),
                  ],
                ),
              ),
            );
          },
          home: Builder(
            builder: (context) => FileDetailScreen(
              id: fileId,
              heroTag: heroTag,
              onClose: () => mvd.MultiViewDesktop.of(context).closeWindow(),
            ),
          ),
        ),
      ),
    );
  }
}
