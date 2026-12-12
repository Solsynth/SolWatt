import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:solwatt/core/desktop_multiview.dart';
import 'package:solwatt/core/desktop_window.dart';
import 'package:solwatt/core/multiview/multiview.dart' as mvd;
import 'package:solwatt/theme.dart';

/// Desktop window frame painted with the app's own chrome.
///
/// The frame is a flat band in the same tone as the shell's navigation rail,
/// so the two read as one continuous spine down the window's edge. The native
/// title bar is hidden (see `main`), so the whole frame is ours to paint.
///
/// macOS keeps the system traffic lights and their 32px band; Windows and
/// Linux get the title and the window buttons on the right. On every other
/// platform the frame is a passthrough.
///
/// The frame deliberately does not wrap its title bar in a `SafeArea`: the
/// title bar is the top of the window, and on macOS the traffic lights already
/// own that strip. Reserving the system inset here would push the page's app
/// bar down and leave a band of bare background above it, when the app bar is
/// supposed to paint that strip itself.
///
/// Under `multiview_desktop` the OS window is owned by the library, not
/// `window_manager` (which cannot resolve a single Flutter view once more than
/// one window exists), so every control goes through [desktop_window].
class AppWindowFrame extends StatefulWidget {
  final Widget child;
  final Widget? title;
  final bool isDesktopPlatform;

  /// What the close button does. The main window quits the app; a secondary
  /// window closes only itself.
  final Future<void> Function()? onClose;

  const AppWindowFrame({
    super.key,
    required this.child,
    this.title,
    this.isDesktopPlatform = false,
    this.onClose,
  });

  static bool get isPlatformDesktop =>
      !kIsWeb && (Platform.isMacOS || Platform.isLinux || Platform.isWindows);

  @override
  State<AppWindowFrame> createState() => _AppWindowFrameState();
}

class _AppWindowFrameState extends State<AppWindowFrame> {
  bool _isMaximized = false;

  @override
  void initState() {
    super.initState();
    if (!widget.isDesktopPlatform || !multiViewDesktopEnabled) return;
    _isMaximized = desktopIsMainWindowMaximized();
    addDesktopWindowListener(_listener);
  }

  @override
  void dispose() {
    if (widget.isDesktopPlatform && multiViewDesktopEnabled) {
      removeDesktopWindowListener(_listener);
    }
    super.dispose();
  }

  late final _MaximizeListener _listener = _MaximizeListener(
    onChanged: (maximized) {
      if (mounted) setState(() => _isMaximized = maximized);
    },
  );

  @override
  Widget build(BuildContext context) {
    if (!widget.isDesktopPlatform) return widget.child;

    return Material(
      // Match the shell's navigation rail so the titlebar and the rail share
      // one surface tone instead of banding against each other.
      color: Theme.of(context).colorScheme.surfaceContainerLowest,
      child: Column(
        children: [
          _buildTitleBar(context),
          Expanded(child: widget.child),
        ],
      ),
    );
  }

  Widget _dragArea(Widget child) {
    if (!multiViewDesktopEnabled) return child;
    return mvd.DragToMoveArea(child: child);
  }

  Widget _buildTitleBar(BuildContext context) {
    if (Platform.isMacOS) {
      return _dragArea(
        SizedBox(
          height: 32,
          child: Stack(alignment: Alignment.center, children: [?widget.title]),
        ),
      );
    }

    return SizedBox(
      height: 48,
      child: Row(
        children: [
          Expanded(
            child: _dragArea(
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: SolSpace.md),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: DefaultTextStyle(
                    style: Theme.of(context).textTheme.labelLarge!.copyWith(
                      color: Theme.of(context).colorScheme.onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                    child: widget.title ?? const SizedBox.shrink(),
                  ),
                ),
              ),
            ),
          ),
          _WindowButton(
            icon: Symbols.remove,
            tooltip: 'minimize'.tr(),
            onPressed: desktopMinimizeMainWindow,
          ),
          _WindowButton(
            icon: _isMaximized ? Symbols.fullscreen_exit : Symbols.fullscreen,
            tooltip: _isMaximized ? 'restore'.tr() : 'maximize'.tr(),
            onPressed: desktopToggleMainWindowMaximize,
          ),
          _WindowButton(
            icon: Symbols.close,
            tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
            onPressed: () {
              final close = widget.onClose;
              if (close != null) {
                close();
              } else {
                desktopCloseMainWindow();
              }
            },
          ),
        ],
      ),
    );
  }
}

class _MaximizeListener extends DesktopWindowListenerAdapter {
  _MaximizeListener({required this.onChanged});

  final ValueChanged<bool> onChanged;

  @override
  void onWindowMaximize() => onChanged(true);

  @override
  void onWindowUnmaximize() => onChanged(false);
}

/// Title bar band for secondary windows that hide the native frame.
///
/// Mirrors the main window's custom frame: macOS keeps the traffic lights in a
/// 32px band with the title centred, while Windows and Linux get minimise,
/// maximise and close buttons that the hidden native frame no longer provides.
/// Wrap the window body in a [Column] with this bar on top so content never
/// runs under the window controls.
class SecondaryWindowTitleBar extends StatelessWidget {
  final Widget? title;

  const SecondaryWindowTitleBar({super.key, this.title});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bar = Material(
      color: theme.colorScheme.surfaceContainerLowest,
      child: SizedBox(
        height: 32,
        width: double.infinity,
        child: Platform.isMacOS
            ? Stack(alignment: Alignment.center, children: [?title])
            : Row(
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: title ?? const SizedBox.shrink(),
                      ),
                    ),
                  ),
                  _WindowButton(
                    icon: Symbols.minimize,
                    tooltip: 'minimize'.tr(),
                    onPressed: () =>
                        mvd.MultiViewDesktop.of(context).minimize(),
                  ),
                  _WindowButton(
                    icon: Symbols.fullscreen,
                    tooltip: 'maximize'.tr(),
                    onPressed: () {
                      final window = mvd.MultiViewDesktop.of(context);
                      if (window.isMaximized()) {
                        window.unmaximize();
                      } else {
                        window.maximize();
                      }
                    },
                  ),
                  _WindowButton(
                    icon: Symbols.close,
                    tooltip: MaterialLocalizations.of(
                      context,
                    ).closeButtonTooltip,
                    onPressed: () =>
                        mvd.MultiViewDesktop.of(context).closeWindow(),
                  ),
                ],
              ),
      ),
    );
    if (!multiViewDesktopEnabled) return bar;
    return mvd.DragToMoveArea(child: bar);
  }
}

class _WindowButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  const _WindowButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      child: IconButton(
        onPressed: onPressed,
        icon: Icon(icon, size: 16),
        color: scheme.onSurfaceVariant,
        style: IconButton.styleFrom(
          minimumSize: const Size(40, 40),
          padding: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(SolRadius.md),
          ),
        ),
      ),
    );
  }
}
