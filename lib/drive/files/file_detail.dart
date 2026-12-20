import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:auto_route/auto_route.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:flutter/services.dart';
import 'package:gap/gap.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:solwatt/core/config.dart';
import 'package:solwatt/core/services/responsive.dart';
import 'package:solwatt/drive/file_permissions.dart';
import 'package:solar_network_foundation/solar_network_foundation.dart';
import 'package:solwatt/drive/widgets/cloud_files.dart';
import 'package:solwatt/shared/widgets/app_scaffold.dart';
import 'package:solwatt/core/widgets/content/file_action_button.dart';
import 'package:solwatt/core/widgets/content/file_info_sheet.dart';
import 'package:solwatt/core/widgets/content/file_viewer_contents.dart';
import 'package:solar_network_sdk/solar_network_sdk.dart';

@RoutePage()
class FileDetailScreen extends HookConsumerWidget {
  final String id;
  final String? heroTag;

  /// Host-provided close behavior. Native windows pass a callback that closes
  /// the window; the route host pops instead.
  final VoidCallback? onClose;

  const FileDetailScreen({
    super.key,
    required this.id,
    this.heroTag,
    this.onClose,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final serverUrl = ref.watch(serverUrlProvider);
    final isWide = isWideScreen(context);
    final fileAsync = ref.watch(driveFileInfoProvider(id));
    final currentItem = fileAsync.asData?.value;

    void closeViewer() {
      final close = onClose;
      if (close != null) {
        close();
        return;
      }
      Navigator.of(context).pop();
    }

    // Animation controller for the drawer
    final animationController = useAnimationController(
      duration: const Duration(milliseconds: 300),
    );
    final animation = useMemoized(
      () => Tween<double>(begin: 0, end: 1).animate(
        CurvedAnimation(parent: animationController, curve: Curves.easeInOut),
      ),
      [animationController],
    );

    final showDrawer = useState(false);

    // Listen to drawer state changes
    useEffect(() {
      void listener() {
        if (!animationController.isAnimating) {
          if (animationController.value == 0) {
            showDrawer.value = false;
          }
        }
      }

      animationController.addListener(listener);
      return () => animationController.removeListener(listener);
    }, [animationController]);

    if (fileAsync.hasError) {
      return AppScaffold(
        isNoBackground: true,
        body: Center(child: Text('${'failedToLoad'.tr()}: ${fileAsync.error}')),
      );
    }

    if (fileAsync.isLoading || currentItem == null) {
      return const AppScaffold(
        isNoBackground: true,
        body: Center(child: CircularProgressIndicator()),
      );
    }

    final file = currentItem;
    final isMedia =
        file.mimeType.startsWith('image') || file.mimeType.startsWith('video');

    void showInfoSheet() {
      if (isWide) {
        // Show as animated right panel on wide screens
        showDrawer.value = !showDrawer.value;
        if (showDrawer.value) {
          animationController.forward();
        } else {
          animationController.reverse();
        }
      } else {
        // Show as bottom sheet on narrow screens
        showModalBottomSheet(
          useRootNavigator: true,
          context: context,
          isScrollControlled: true,
          builder: (context) => FileInfoSheet(item: file),
        );
      }
    }

    return Stack(
      children: [
        _buildBackground(file, serverUrl, scheme),
        AppScaffold(
          isNoBackground: true,
          appBar: AppBar(
            elevation: 0,
            toolbarHeight: isMedia ? 64 : kToolbarHeight,
            backgroundColor: Colors.transparent,
            foregroundColor: isMedia ? Colors.white : scheme.onSurface,
            systemOverlayStyle: isMedia
                ? SystemUiOverlayStyle.light
                : (theme.brightness == Brightness.dark
                      ? SystemUiOverlayStyle.light
                      : SystemUiOverlayStyle.dark),
            flexibleSpace: isMedia
                ? DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.black.withValues(alpha: 0.55),
                          Colors.black.withValues(alpha: 0.0),
                        ],
                      ),
                    ),
                  )
                : null,
            leading: Center(
              child: MediaIconButton(
                icon: Icons.close,
                onPressed: closeViewer,
                tooltip: 'close'.tr(),
              ),
            ),
            titleSpacing: 8,
            title: _FileTitle(
              file: file,
              isMedia: isMedia,
              foregroundColor: isMedia ? Colors.white : scheme.onSurface,
            ),
            actions: _buildAppBarActions(context, ref, file, showInfoSheet),
          ),
          body: LayoutBuilder(
            builder: (context, constraints) {
              return AnimatedBuilder(
                animation: animation,
                builder: (context, child) {
                  return Stack(
                    children: [
                      // Main content area - resizes with animation
                      Positioned(
                        left: 0,
                        top: 0,
                        bottom: 0,
                        width: constraints.maxWidth - animation.value * 400,
                        child: _buildMainContent(context, ref, serverUrl, file),
                      ),
                      // Animated drawer panel - overlays
                      if (isWide)
                        Positioned(
                          right: 0,
                          top: 0,
                          bottom: 0,
                          width: 400,
                          child: Transform.translate(
                            offset: Offset((1 - animation.value) * 400, 0),
                            child: SizedBox(
                              width: 400,
                              child: Material(
                                color: Theme.of(
                                  context,
                                ).colorScheme.surfaceContainer,
                                elevation: 8,
                                child: FileInfoSheet(
                                  item: file,
                                  onClose: showInfoSheet,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  List<Widget> _buildAppBarActions(
    BuildContext context,
    WidgetRef ref,
    SnCloudFile item,
    VoidCallback showInfoSheet,
  ) {
    final actions = <Widget>[];

    // Add content-specific actions
    switch (item.mimeType.split('/').firstOrNull) {
      case 'image':
        if (!kIsWeb) {
          actions.add(
            Center(
              child: MediaIconButton(
                icon: Icons.save_alt,
                tooltip: 'save'.tr(),
                onPressed: () => ref
                    .read(driveFileDownloaderProvider)
                    .saveToGallery(
                      item,
                      useDownloadsFolder:
                          HardwareKeyboard.instance.isShiftPressed,
                    ),
              ),
            ),
          );
        }
        break;
      default:
        if (!kIsWeb) {
          actions.add(
            Center(
              child: MediaIconButton(
                icon: Icons.save_alt,
                tooltip: 'download'.tr(),
                onPressed: () => ref
                    .read(driveFileDownloaderProvider)
                    .downloadWithProgress(
                      item,
                      useDownloadsFolder:
                          HardwareKeyboard.instance.isShiftPressed,
                    ),
              ),
            ),
          );
        }
        break;
    }

    actions.add(const Gap(6));
    actions.add(
      Center(
        child: MediaIconButton(
          icon: Icons.info_outline,
          tooltip: 'info'.tr(),
          onPressed: showInfoSheet,
        ),
      ),
    );
    actions.add(const Gap(10));

    return actions;
  }

  Widget _buildContent(
    BuildContext context,
    WidgetRef ref,
    String serverUrl,
    SnCloudFile item, {
    double bottomInset = 0,
  }) {
    final uri = '$serverUrl/drive/files/${item.id}';
    final previewKind = detectFilePreviewKind(
      filename: item.name,
      mimeType: item.mimeType,
    );
    final preferWebView =
        previewKind == FilePreviewKind.presentation ||
        previewKind == FilePreviewKind.spreadsheet;

    Widget content = switch (item.mimeType.split('/').firstOrNull) {
      'image' => ImageFileContent(item: item, bottomInset: bottomInset),
      'video' => VideoFileContent(
        item: item,
        uri: uri,
        bottomInset: bottomInset,
      ),
      'audio' => AudioFileContent(item: item, uri: uri),
      // Plain text is editable in place, so it keeps the text viewer rather
      // than the read-only document preview.
      _ when item.mimeType.startsWith('text/') == true => TextFileContent(
        item: item,
        onSaved: (_) => ref.invalidate(driveFileInfoProvider(item.id)),
      ),
      // Office presentations and spreadsheets render best in the server's web
      // preview; the in-memory parser is the fallback.
      _ when preferWebView => WebPreviewFileContent(
        item: item,
        fallbackBuilder: (_) => DocumentFileContent(
          item: item,
          uri: uri,
          showFrame: false,
          allowWebFallback: false,
        ),
      ),
      // PDF, Word, archives, structured data and code go through Socommon's
      // shared file preview engine.
      _ when previewKind != FilePreviewKind.unsupported => DocumentFileContent(
        item: item,
        uri: uri,
        showFrame: false,
      ),
      _ => WebPreviewFileContent(item: item),
    };

    if (heroTag != null && item.mimeType.startsWith('image') == true) {
      content = Hero(tag: heroTag!, child: content);
    }

    return content;
  }

  Widget _buildMainContent(
    BuildContext context,
    WidgetRef ref,
    String serverUrl,
    SnCloudFile item,
  ) {
    // Media controls use the reduced height: the sheet pads its own body.
    return _buildContent(context, ref, serverUrl, item, bottomInset: 0);
  }

  Widget _buildBackground(
    SnCloudFile item,
    String serverUrl,
    ColorScheme scheme,
  ) {
    final uri = '$serverUrl/drive/files/${item.id}?thumbnail=true';
    final isVideo = item.mimeType.startsWith('video') == true;
    final isImage = item.mimeType.startsWith('image') == true;

    if (isVideo || isImage) {
      return ClipRect(
        child: Stack(
          fit: StackFit.expand,
          children: [
            Positioned.fill(
              child: isImage
                  ? CloudImageWidget(
                      file: item,
                      fit: BoxFit.cover,
                      noBlurhash: true,
                    )
                  : Image.network(
                      uri,
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stackTrace) =>
                          Container(color: Colors.black),
                    ),
            ),
            BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 40, sigmaY: 40),
              child: Container(color: Colors.black.withValues(alpha: 0.45)),
            ),
          ],
        ),
      );
    }

    // Images and video get an immersive black stage; every other preview and
    // viewer paints with the app theme and needs its surface behind it.
    return ColoredBox(color: scheme.surface);
  }
}

class _FileTitle extends StatelessWidget {
  final SnCloudFile file;
  final bool isMedia;
  final Color foregroundColor;

  const _FileTitle({
    required this.file,
    required this.isMedia,
    required this.foregroundColor,
  });

  @override
  Widget build(BuildContext context) {
    final name = file.name.isEmpty ? 'fileDetails'.tr() : file.name;
    final meta = <String>[
      if (file.mimeType.isNotEmpty) file.mimeType,
      if (file.size > 0) formatFileSize(file.size),
    ].join(' · ');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: foregroundColor,
            fontSize: isMedia ? 16 : 18,
            fontWeight: FontWeight.w600,
          ),
        ),
        if (meta.isNotEmpty)
          Text(
            meta,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: foregroundColor.withValues(alpha: 0.72),
              fontSize: 12,
              fontWeight: FontWeight.w400,
            ),
          ),
      ],
    );
  }
}
