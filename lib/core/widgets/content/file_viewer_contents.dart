import 'dart:collection';
import 'dart:convert';
import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:gap/gap.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:solwatt/core/config.dart';
import 'package:solwatt/core/network.dart';
import 'package:solwatt/drive/file_permissions.dart';
import 'package:solwatt/shared/widgets/alert.dart';
import 'package:solwatt/shared/widgets/content/audio.dart';
import 'package:solwatt/shared/widgets/content/video.dart';
import 'package:solar_network_foundation/solar_network_foundation.dart';
import 'package:solwatt/drive/widgets/cloud_files.dart';
import 'package:solwatt/core/widgets/content/exif_info_overlay.dart';
import 'package:solwatt/core/widgets/content/file_info_sheet.dart';
import 'package:solwatt/core/widgets/content/image_control_overlay.dart';
import 'package:solwatt/core/widgets/content/image_quality_loading.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:photo_view/photo_view.dart';
import 'package:solar_network_sdk/solar_network_sdk.dart';
import 'package:solwatt/ui/markdown.dart';
import 'package:solwatt/workspace/editor/solar_editor.dart';

/// Text file viewer with an optional in-place editor.
///
/// Markdown files render through [MarkdownTextContent] and are edited with the
/// same block editor as pages and mail (`SolarBlockEditor`), so a document
/// looks the same here as it does in the composer; the toolbar's source toggle
/// falls back to a plain-text field for bytes that are not prose. Saving
/// replaces the file's bytes through `PUT /drive/files/:id/content` (DysonFS
/// `PUT /api/files/:id/content`): the backing object is overwritten in place,
/// so the file keeps its id, parent and permissions, and the server queues a
/// rehash to refresh hash/MIME/derived content. The server stays the authority
/// on writes — a rejected save (no write permission, file locked by another
/// editor) is surfaced, not hidden.
class TextFileContent extends HookConsumerWidget {
  final IDisplayableCloudFile item;

  /// Workspace the file is stored under, when it is a workspace file. Without
  /// it the gateway cannot resolve a workspace-scoped Drive file.
  final String? workspaceId;

  /// Whether the editor is offered. Read-only surfaces (attachment previews)
  /// pass `false` and keep the plain viewer.
  final bool editable;

  /// Handed the refreshed metadata after a successful save, for callers that
  /// hold their own copy of the file (tabs, inspector, list rows).
  final ValueChanged<SnCloudFile>? onSaved;

  const TextFileContent({
    super.key,
    required this.item,
    this.workspaceId,
    this.editable = true,
    this.onSaved,
  });

  bool get _isMarkdown {
    if (item.mimeType == 'text/markdown') return true;
    final name = item.name.toLowerCase();
    return name.endsWith('.md') || name.endsWith('.markdown');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final serverUrl = ref.watch(serverUrlProvider);
    final uri = Uri.parse('$serverUrl/drive/files/${item.id}').replace(
      queryParameters: {
        if (workspaceId != null && workspaceId!.isNotEmpty)
          'workspace_id': workspaceId!,
      },
    );
    // The bare file route only serves reads; overwriting bytes lives on the
    // `/content` sub-route (DysonFS `PUT /api/files/:id/content`).
    final contentUri = uri.replace(path: '${uri.path}/content').toString();
    final client = ref.read(solarNetworkClientProvider);

    final text = useState<String?>(null);
    final loadError = useState<Object?>(null);
    final isLoading = useState(true);
    final isEditing = useState(false);
    final isSaving = useState(false);
    final showSource = useState(false);
    final controller = useTextEditingController();
    // Markdown is what the shared block editor round-trips; plain text and
    // code stay on the monospace field so indentation and syntax survive.
    final editor = useMemoized(
      () => editable && _isMarkdown
          ? createSolarEditor(
              ref: ref,
              placeholder: 'fileContentPlaceholder'.tr(),
              workspaceId: workspaceId,
            )
          : null,
      [item.id, editable],
    );
    // The editor normalizes markdown on load, so the dirty check baselines on
    // its serialization rather than the raw bytes.
    final savedMarkdown = useState('');
    final editorFocus = useMemoized(() => FocusNode(), []);
    // Bumped on every editor transaction so the dirty marker follows the block
    // editor the same way useListenable follows the text field.
    final editorRevision = useState(0);
    // Rebuild on every keystroke so the dirty marker and save button follow.
    useListenable(controller);

    // A new file starts fresh, even when the caller reuses this widget.
    useEffect(() {
      showSource.value = false;
      isEditing.value = false;
      return null;
    }, [item.id]);

    useEffect(() {
      final target = editor;
      if (target == null) return null;
      void bump() => editorRevision.value++;
      target.contentChanged.addListener(bump);
      return () {
        target.contentChanged.removeListener(bump);
        target.dispose();
      };
    }, [editor]);
    useEffect(
      () =>
          () => editorFocus.dispose(),
      [editorFocus],
    );

    /// Whether editing runs through the block editor rather than the raw field.
    final usesBlockEditor = _isMarkdown && !showSource.value && editor != null;

    useEffect(() {
      var cancelled = false;
      isLoading.value = true;
      loadError.value = null;
      client.dio
          .get<String>(
            uri.toString(),
            options: Options(responseType: ResponseType.plain),
          )
          .then((response) {
            if (cancelled) return;
            final body = response.data ?? '';
            text.value = body;
            controller.text = body;
            final target = editor;
            if (target != null) {
              target.setMarkdown(body);
              savedMarkdown.value = target.markdown;
            }
            isLoading.value = false;
          })
          .catchError((Object error) {
            if (cancelled) return;
            loadError.value = error;
            isLoading.value = false;
          });
      return () => cancelled = true;
    }, [uri, editor]);

    Future<void> save() async {
      final content = usesBlockEditor ? editor.markdown : controller.text;
      isSaving.value = true;
      try {
        final response = await client.dio.put<Map<String, dynamic>>(
          contentUri,
          data: content,
          options: Options(contentType: 'text/plain; charset=utf-8'),
        );
        text.value = content;
        final target = editor;
        if (target != null) {
          // Saving from the source field leaves the block editor on the old
          // document; adopt the accepted bytes before leaving edit mode.
          if (!usesBlockEditor) target.setMarkdown(content);
          savedMarkdown.value = target.markdown;
        }
        isEditing.value = false;
        final payload = response.data;
        if (payload != null) {
          final updated = SnCloudFile.fromJson(payload);
          ref.invalidate(driveFileInfoProvider(updated.id));
          onSaved?.call(updated);
        }
        showSnackBar('fileSaved'.tr());
      } catch (error) {
        showSnackBar('fileSaveFailed'.tr(args: [_driveErrorLabel(error)]));
      } finally {
        isSaving.value = false;
      }
    }

    Future<void> discard() async {
      final saved = text.value ?? '';
      final dirty = usesBlockEditor
          ? editor.markdown != savedMarkdown.value
          : controller.text != saved;
      if (dirty) {
        final confirmed = await showConfirmAlert(
          'discardChangesPrompt'.tr(),
          'discardChanges'.tr(),
          isDanger: true,
        );
        if (!confirmed) return;
      }
      controller.text = saved;
      editor?.setMarkdown(saved);
      isEditing.value = false;
    }

    /// Flips between the block editor and the raw Markdown field, carrying the
    /// current draft across so neither surface throws away edits.
    void toggleSource() {
      final target = editor;
      if (isEditing.value && target != null) {
        if (showSource.value) {
          target.setMarkdown(controller.text);
          // The source field owned the caret; hand it back to the block editor.
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (editorFocus.context != null) editorFocus.requestFocus();
          });
        } else {
          final saved = text.value ?? '';
          // A pristine document hands the field the exact bytes that were
          // loaded, not the editor's normalized Markdown.
          controller.text = target.markdown == savedMarkdown.value
              ? saved
              : target.markdown;
        }
      }
      showSource.value = !showSource.value;
    }

    void beginEditing() {
      isEditing.value = true;
      if (usesBlockEditor) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (editorFocus.context != null) editorFocus.requestFocus();
        });
      }
    }

    if (isLoading.value) {
      return const Center(child: CircularProgressIndicator());
    }
    if (loadError.value != null) {
      return Center(
        child: Text(
          'fileContentLoadFailed'.tr(
            args: [_driveErrorLabel(loadError.value!)],
          ),
        ),
      );
    }

    final content = text.value ?? '';
    final isDirty =
        isEditing.value &&
        (usesBlockEditor
            ? editor.markdown != savedMarkdown.value
            : controller.text != content);

    Widget viewer;
    if (isEditing.value) {
      final target = editor;
      if (usesBlockEditor && target != null) {
        viewer = Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
          child: solarBlockEditor(target, focusNode: editorFocus),
        );
      } else {
        viewer = TextField(
          controller: controller,
          expands: true,
          maxLines: null,
          autofocus: true,
          textAlignVertical: TextAlignVertical.top,
          style: const TextStyle(fontFamily: 'monospace', fontSize: 14),
          decoration: const InputDecoration(
            border: InputBorder.none,
            contentPadding: EdgeInsets.all(16),
          ),
        );
      }
    } else if (_isMarkdown && !showSource.value) {
      viewer = SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: MarkdownTextContent(content: content),
      );
    } else {
      viewer = SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: SelectableText(
          content,
          style: const TextStyle(fontFamily: 'monospace', fontSize: 14),
        ),
      );
    }

    final scheme = Theme.of(context).colorScheme;
    final showToolbar = editable || _isMarkdown;
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showToolbar)
          Material(
            color: scheme.surfaceContainerLow,
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: scheme.outlineVariant.withValues(alpha: 0.55),
                  ),
                ),
              ),
              child: SizedBox(
                height: 40,
                child: Row(
                  children: [
                    if (isEditing.value) ...[
                      const Gap(8),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        iconSize: 18,
                        tooltip: 'cancel'.tr(),
                        onPressed: isSaving.value ? null : discard,
                        icon: const Icon(Symbols.close),
                      ),
                      if (_isMarkdown)
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          iconSize: 18,
                          tooltip: showSource.value
                              ? 'markdownPreview'.tr()
                              : 'markdownSource'.tr(),
                          onPressed: toggleSource,
                          icon: Icon(
                            showSource.value
                                ? Symbols.visibility
                                : Symbols.code,
                          ),
                        ),
                    ] else if (_isMarkdown)
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        iconSize: 18,
                        tooltip: showSource.value
                            ? 'markdownPreview'.tr()
                            : 'markdownSource'.tr(),
                        onPressed: toggleSource,
                        icon: Icon(
                          showSource.value ? Symbols.visibility : Symbols.code,
                        ),
                      ),
                    const Spacer(),
                    if (isEditing.value) ...[
                      if (isDirty)
                        Tooltip(
                          message: 'unsavedChanges'.tr(),
                          child: Icon(
                            Symbols.circle,
                            size: 8,
                            color: scheme.primary,
                          ),
                        ),
                      const Gap(8),
                      TextButton.icon(
                        onPressed: isSaving.value ? null : save,
                        icon: isSaving.value
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Symbols.save, size: 18),
                        label: Text('save'.tr()),
                      ),
                    ] else if (editable)
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        iconSize: 18,
                        tooltip: 'editFileContent'.tr(),
                        onPressed: beginEditing,
                        icon: const Icon(Symbols.edit),
                      ),
                    const Gap(4),
                  ],
                ),
              ),
            ),
          ),
        Expanded(child: viewer),
      ],
    );

    if (!editable) return body;
    // ⌘S/Ctrl+S saves without leaving the keyboard.
    void saveNow() {
      if (isEditing.value && !isSaving.value) save();
    }

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyS, meta: true): saveNow,
        const SingleActivator(LogicalKeyboardKey.keyS, control: true): saveNow,
      },
      child: body,
    );
  }
}

/// Human-readable label for a failed drive request: the server's `error` field
/// when present, else the HTTP status, else the raw error.
String _driveErrorLabel(Object error) {
  if (error is DioException) {
    final data = error.response?.data;
    if (data is Map && data['error'] is String) return data['error'] as String;
    final status = error.response?.statusCode;
    if (status != null) return 'HTTP $status';
  }
  return error.toString();
}

class ImageFileContent extends HookConsumerWidget {
  final IDisplayableCloudFile item;

  /// Workspace the file is stored under, when it is a workspace file. Without
  /// it the gateway cannot resolve a workspace-scoped Drive file.
  final String? workspaceId;
  final double bottomInset;

  /// Zoom/rotation controller owned by the caller. The lightbox passes its own
  /// so it can tell a zoomed image (which pans on drag) from a resting one
  /// (which may be swiped away).
  final PhotoViewController? controller;

  /// Scale-state controller, exposed for the same reason as [controller].
  final PhotoViewScaleStateController? scaleStateController;

  const ImageFileContent({
    required this.item,
    this.workspaceId,
    this.bottomInset = 0,
    this.controller,
    this.scaleStateController,
    super.key,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ownedController = useMemoized(() => PhotoViewController(), []);
    final photoViewController = controller ?? ownedController;
    final rotation = useState(0);

    final hasExifData = ExifInfoOverlay.precheck(item);
    final showOriginal = useState(false);
    final showExif = useState(hasExifData);
    final safeBottom = MediaQuery.of(context).padding.bottom;
    final serverUrl = ref.watch(serverUrlProvider);
    final imageProvider = CloudImageWidget.provider(
      file: item,
      serverUrl: serverUrl,
      original: showOriginal.value,
      workspaceId: workspaceId,
    );
    final qualityLoad = useImageQualityLoad(
      provider: imageProvider,
      showOriginal: showOriginal.value,
      reloadToken: item.id,
    );

    return LayoutBuilder(
      builder: (context, constraints) => Stack(
        children: [
          Positioned.fill(
            child: Listener(
              onPointerSignal: (pointerSignal) {
                try {
                  final delta =
                      (pointerSignal as dynamic).scrollDelta.dy as double?;
                  if (delta != null && delta != 0) {
                    final currentScale = photoViewController.scale ?? 1.0;
                    final newScale = delta > 0
                        ? currentScale * 0.9
                        : currentScale * 1.1;
                    final clampedScale = newScale.clamp(0.1, 10.0);
                    photoViewController.scale = clampedScale;
                  }
                } catch (_) {
                  // Ignore non-scroll events.
                }
              },
              child: PhotoView(
                backgroundDecoration: const BoxDecoration(
                  color: Colors.transparent,
                ),
                controller: photoViewController,
                scaleStateController: scaleStateController,
                imageProvider: imageProvider,
                customSize: Size(constraints.maxWidth, constraints.maxHeight),
                basePosition: Alignment.center,
                filterQuality: FilterQuality.high,
                minScale: PhotoViewComputedScale.contained * 0.9,
                maxScale: PhotoViewComputedScale.covered * 3,
                initialScale: PhotoViewComputedScale.contained,
                gaplessPlayback: true,
              ),
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: ImageQualityProgressBar(
              isLoading: qualityLoad.isLoading,
              progress: qualityLoad.progress,
              loadingOriginal: showOriginal.value,
              // Body already sits below the app bar / status area.
              avoidTopSafeArea: false,
            ),
          ),
          if (showExif.value)
            Positioned(
              bottom: safeBottom + 68 + bottomInset,
              left: 16,
              right: 16,
              child: ExifInfoOverlay(item: item),
            ),
          ImageControlOverlay(
            photoViewController: photoViewController,
            rotation: rotation,
            showOriginal: showOriginal.value,
            isQualityLoading: qualityLoad.isLoading,
            onToggleQuality: () {
              qualityLoad.beginLoad();
              showOriginal.value = !showOriginal.value;
            },
            showExifInfo: showExif.value,
            onToggleExif: () {
              showExif.value = !showExif.value;
            },
            hasExifData: hasExifData,
            bottomOffset: bottomInset,
          ),
        ],
      ),
    );
  }
}

class VideoFileContent extends HookConsumerWidget {
  final SnCloudFile item;
  final String uri;
  final double bottomInset;

  const VideoFileContent({
    required this.item,
    required this.uri,
    this.bottomInset = 0,
    super.key,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    var ratio = item.ratio;
    if (ratio == 0 || ratio == null) ratio = 16 / 9;

    return LayoutBuilder(
      builder: (context, constraints) {
        final availableHeight = math.max(
          160.0,
          constraints.maxHeight - bottomInset - 24,
        );
        final availableWidth = constraints.maxWidth - 32;
        final widthByHeight = availableHeight * ratio!;
        final heightByWidth = availableWidth / ratio;
        final useWidthBound = heightByWidth <= availableHeight;
        final videoWidth = useWidthBound ? availableWidth : widthByHeight;
        final videoHeight = useWidthBound ? heightByWidth : availableHeight;

        return Padding(
          padding: EdgeInsets.only(bottom: bottomInset > 0 ? 8 : 0),
          child: Center(
            child: SizedBox(
              width: videoWidth.clamp(120.0, availableWidth),
              height: videoHeight.clamp(120.0, availableHeight),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: UniversalVideo(
                  uri: uri,
                  autoplay: true,
                  aspectRatio: ratio,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class AudioFileContent extends HookConsumerWidget {
  final SnCloudFile item;
  final String uri;

  const AudioFileContent({required this.item, required this.uri, super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: math.min(360, MediaQuery.of(context).size.width * 0.8),
        ),
        child: UniversalAudio(uri: uri, filename: item.name),
      ),
    );
  }
}

/// App-themed Markdown body for [SolarRemoteFilePreview].
Widget solwattFilePreviewMarkdownBuilder(
  BuildContext context,
  String source, {
  bool compact = false,
}) {
  final theme = Theme.of(context);
  return MarkdownTextContent(
    content: source,
    selectable: false,
    textStyle: theme.textTheme.bodyMedium?.copyWith(
      fontSize: compact ? 13 : null,
      height: compact ? 1.55 : 1.65,
      color: theme.colorScheme.onSurface,
    ),
  );
}

/// Monospace code style for [SolarRemoteFilePreview].
TextStyle solwattFilePreviewCodeStyle(BuildContext context) {
  return TextStyle(
    fontFamily: 'monospace',
    fontSize: 13,
    height: 1.5,
    color: Theme.of(context).colorScheme.onSurface,
  );
}

/// Renders the documents the Drive cannot show natively — PDF, Word,
/// presentations, spreadsheets, archives, structured data and code — through
/// the shared Socommon preview engine, which parses the bytes in memory.
class DocumentFileContent extends ConsumerWidget {
  final SnCloudFile item;
  final String uri;
  final bool compact;
  final bool showFrame;
  final bool allowWebFallback;

  const DocumentFileContent({
    required this.item,
    required this.uri,
    this.compact = false,
    this.showFrame = false,
    this.allowWebFallback = true,
    super.key,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dio = ref.watch(solarNetworkClientProvider).dio;
    return SolarRemoteFilePreview(
      dio: dio,
      uri: uri,
      filename: item.name,
      mimeType: item.mimeType,
      fileSize: item.size > 0 ? item.size : null,
      compact: compact,
      showFrame: showFrame,
      markdownBuilder: (ctx, source) =>
          solwattFilePreviewMarkdownBuilder(ctx, source, compact: compact),
      codeTextStyle: solwattFilePreviewCodeStyle(context),
      onCopied: () => showSnackBar('copiedToClipboard'.tr()),
      fallbackBuilder: (_) => allowWebFallback
          ? WebPreviewFileContent(item: item)
          : GenericFileContent(item: item),
    );
  }
}

/// Discovers the server's bare `/preview/:id` URL via
/// `GET /drive/files/:id/preview` and renders it in an authenticated
/// [InAppWebView], injecting `Authorization` only on same-origin API calls so
/// signed storage URLs stay credential-free. Falls back to [fallbackBuilder]
/// (defaulting to [GenericFileContent]) when the file is not web-previewable
/// or loading fails.
class WebPreviewFileContent extends HookConsumerWidget {
  final SnCloudFile item;
  final WidgetBuilder? fallbackBuilder;

  const WebPreviewFileContent({
    required this.item,
    this.fallbackBuilder,
    super.key,
  });

  static String _buildAuthFetchShim(
    String bearerToken, {
    required List<String> allowedOrigins,
    required bool isDark,
  }) {
    final encodedHeader = jsonEncode('Bearer $bearerToken');
    final encodedOrigins = jsonEncode(allowedOrigins);
    final themeValue = isDark ? 'dark' : 'light';
    return '''
(function() {
  try { localStorage.setItem('snfs.theme', '$themeValue'); } catch (_) {}
  var auth = $encodedHeader;
  var allowedOrigins = $encodedOrigins;
  function shouldAuthorize(input) {
    try {
      var raw = typeof input === 'string' ? input : (input && input.url ? input.url : '');
      var u = new URL(raw, window.location.origin);
      if (u.origin === window.location.origin) return true;
      for (var i = 0; i < allowedOrigins.length; i++) {
        if (u.origin === allowedOrigins[i]) return true;
      }
      return false;
    } catch (_) {
      return false;
    }
  }
  if (window.fetch) {
    var origFetch = window.fetch;
    window.fetch = function(input, init) {
      if (shouldAuthorize(input)) {
        var nextInit = Object.assign({}, init);
        var h = new Headers(
          nextInit.headers ||
            (typeof input !== 'string' && input && input.headers ? input.headers : undefined)
        );
        if (!h.has('Authorization')) h.set('Authorization', auth);
        nextInit.headers = h;
        if (typeof Request !== 'undefined' && input instanceof Request) {
          return origFetch.call(this, new Request(input, { headers: h }));
        }
        return origFetch.call(this, input, nextInit);
      }
      return origFetch.call(this, input, init);
    };
  }
  if (window.XMLHttpRequest) {
    var origOpen = XMLHttpRequest.prototype.open;
    var origSetHeader = XMLHttpRequest.prototype.setRequestHeader;
    var origSend = XMLHttpRequest.prototype.send;
    XMLHttpRequest.prototype.open = function(method, url) {
      this.__solwattAuth = shouldAuthorize(url);
      this.__solwattHasAuth = false;
      return origOpen.apply(this, arguments);
    };
    XMLHttpRequest.prototype.setRequestHeader = function(name, value) {
      if (typeof name === 'string' && name.toLowerCase() === 'authorization') {
        this.__solwattHasAuth = true;
      }
      return origSetHeader.apply(this, arguments);
    };
    XMLHttpRequest.prototype.send = function() {
      if (this.__solwattAuth && !this.__solwattHasAuth) {
        try { origSetHeader.call(this, 'Authorization', auth); } catch (_) {}
      }
      return origSend.apply(this, arguments);
    };
  }
})();
''';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Widget buildFallback(BuildContext ctx) =>
        fallbackBuilder?.call(ctx) ?? GenericFileContent(item: item);

    if (kIsWeb) return buildFallback(context);

    final dio = ref.watch(solarNetworkClientProvider).dio;
    final serverUrl = ref.watch(serverUrlProvider);
    final webFailed = useState(false);
    final isLoading = useState(true);
    final progress = useState(0.0);

    final discoveryFuture = useMemoized(() async {
      try {
        final resp = await dio.get('/drive/files/${item.id}/preview');
        final data = resp.data;
        if (data is Map) {
          final previewable = data['previewable'] == true;
          final rawUrl = data['url']?.toString().trim() ?? '';
          if (previewable && rawUrl.isNotEmpty) {
            // Read token after dio.get so any refresh interceptor has run.
            final freshToken = ref.read(tokenProvider)?.token;
            return (url: rawUrl, token: freshToken);
          }
        }
      } catch (_) {
        // Fall back when discovery fails.
      }
      return null;
    }, [item.id]);

    if (webFailed.value) {
      return buildFallback(context);
    }

    return FutureBuilder<({String url, String? token})?>(
      future: discoveryFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return _WebPreviewLoading(title: item.name, progress: progress.value);
        }
        final resolved = snapshot.data;
        if (resolved == null || resolved.url.isEmpty) {
          return buildFallback(context);
        }

        final previewUrl = resolved.url;
        final token = resolved.token ?? ref.read(tokenProvider)?.token;
        final hasToken = token != null && token.isNotEmpty;
        final headers = <String, String>{
          if (hasToken) 'Authorization': 'Bearer $token',
        };
        final previewOrigin = Uri.tryParse(previewUrl)?.origin;
        final apiOrigin = Uri.tryParse(serverUrl)?.origin;
        final allowedOrigins = <String>[
          if (previewOrigin != null && previewOrigin.isNotEmpty) previewOrigin,
          if (apiOrigin != null && apiOrigin.isNotEmpty) apiOrigin,
        ];
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final userScripts = hasToken
            ? UnmodifiableListView<UserScript>([
                UserScript(
                  source: _buildAuthFetchShim(
                    token,
                    allowedOrigins: allowedOrigins,
                    isDark: isDark,
                  ),
                  injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
                  forMainFrameOnly: false,
                ),
              ])
            : null;

        return Stack(
          children: [
            Positioned.fill(
              child: InAppWebView(
                initialUrlRequest: URLRequest(
                  url: WebUri(previewUrl),
                  headers: headers,
                ),
                initialUserScripts: userScripts,
                initialSettings: InAppWebViewSettings(
                  transparentBackground: true,
                  mediaPlaybackRequiresUserGesture: false,
                ),
                onLoadStart: (_, _) {
                  isLoading.value = true;
                },
                onProgressChanged: (_, p) {
                  progress.value = p / 100.0;
                },
                onLoadStop: (_, _) {
                  isLoading.value = false;
                },
                onReceivedError: (_, request, error) {
                  if (request.isForMainFrame ?? true) {
                    isLoading.value = false;
                    webFailed.value = true;
                  }
                },
                onReceivedHttpError: (_, request, errorResponse) {
                  if ((request.isForMainFrame ?? true) &&
                      (errorResponse.statusCode ?? 0) >= 400) {
                    isLoading.value = false;
                    webFailed.value = true;
                  }
                },
              ),
            ),
            if (isLoading.value)
              Positioned.fill(
                child: _WebPreviewLoading(
                  title: item.name,
                  progress: progress.value,
                ),
              ),
          ],
        );
      },
    );
  }
}

class _WebPreviewLoading extends StatelessWidget {
  final String title;
  final double progress;

  const _WebPreviewLoading({required this.title, required this.progress});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ColoredBox(
      color: scheme.surface,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Symbols.preview, size: 40, color: scheme.onSurfaceVariant),
            const Gap(12),
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: scheme.onSurface),
            ),
            const Gap(16),
            SizedBox(
              width: 160,
              child: LinearProgressIndicator(
                value: progress > 0 ? progress : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class GenericFileContent extends HookConsumerWidget {
  final SnCloudFile item;

  const GenericFileContent({required this.item, super.key});

  void _openWebPreview(BuildContext context) {
    final url = 'https://solian.app/files/${item.id}';
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      builder: (context) => DraggableScrollableSheet(
        initialChildSize: 0.9,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        expand: false,
        builder: (context, scrollController) => Column(
          children: [
            AppBar(
              title: Text(item.name),
              leading: IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.of(context).pop(),
              ),
              actions: [
                IconButton(icon: const Icon(Symbols.refresh), onPressed: () {}),
              ],
            ),
            Expanded(
              child: InAppWebView(
                initialUrlRequest: URLRequest(url: WebUri(url)),
                initialSettings: InAppWebViewSettings(
                  useShouldOverrideUrlLoading: true,
                  mediaPlaybackRequiresUserGesture: false,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Symbols.insert_drive_file,
            size: 64,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          const Gap(16),
          Text(
            item.name,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: Theme.of(context).colorScheme.onSurface,
            ),
            textAlign: TextAlign.center,
          ),
          const Gap(8),
          Text(
            formatFileSize(item.size),
            style: TextStyle(
              fontSize: 16,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const Gap(24),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              FilledButton.icon(
                onPressed: () => ref
                    .read(driveFileDownloaderProvider)
                    .downloadFile(
                      item,
                      useDownloadsFolder:
                          HardwareKeyboard.instance.isShiftPressed,
                    ),
                icon: const Icon(Symbols.download),
                label: Text('download').tr(),
              ),
              const Gap(12),
              FilledButton.tonalIcon(
                onPressed: () => _openWebPreview(context),
                icon: const Icon(Symbols.open_in_browser),
                label: Text('previewInWeb').tr(),
              ),
              const Gap(12),
              OutlinedButton.icon(
                onPressed: () {
                  showModalBottomSheet(
                    useRootNavigator: true,
                    context: context,
                    isScrollControlled: true,
                    builder: (context) => FileInfoSheet(item: item),
                  );
                },
                icon: const Icon(Symbols.info),
                label: Text('info').tr(),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
