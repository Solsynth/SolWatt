import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:solwatt/workspace/workspace_models.dart';

/// What the phone bottom bar's round plus button does on the active lens.
@immutable
class MobileCreateAction {
  const MobileCreateAction({required this.tooltip, this.onPressed});

  final String tooltip;

  /// Null disables the button while the page still owns it — for example a
  /// list that is currently in multi-select mode.
  final VoidCallback? onPressed;
}

/// One page's published action, tagged with the registration that owns it so
/// a retiring page cannot remove its replacement.
@immutable
class MobileCreateActionEntry {
  const MobileCreateActionEntry({required this.token, required this.action});

  final Object token;
  final MobileCreateAction action;
}

final mobileCreateActionsProvider =
    NotifierProvider<
      MobileCreateActionsNotifier,
      Map<WorkspaceLens, MobileCreateActionEntry>
    >(MobileCreateActionsNotifier.new);

class MobileCreateActionsNotifier
    extends Notifier<Map<WorkspaceLens, MobileCreateActionEntry>> {
  @override
  Map<WorkspaceLens, MobileCreateActionEntry> build() => const {};

  void register(WorkspaceLens lens, Object token, MobileCreateAction action) {
    if (!ref.mounted) return;
    final current = state[lens];
    if (current != null &&
        identical(current.token, token) &&
        current.action.tooltip == action.tooltip &&
        current.action.onPressed == action.onPressed) {
      return;
    }
    state = {
      ...state,
      lens: MobileCreateActionEntry(token: token, action: action),
    };
  }

  void unregister(WorkspaceLens lens, Object token) {
    if (!ref.mounted) return;
    final current = state[lens];
    if (current == null || !identical(current.token, token)) return;
    state = Map.of(state)..remove(lens);
  }
}

/// Publishes [action] for [lens] while this widget is mounted, so the shell's
/// phone plus button becomes this page's primary create action.
///
/// [changes] names the values [action] closes over. A rebuild whose values are
/// unchanged leaves the published action alone; when one changes, the action
/// is replaced with the fresh closure.
class MobileCreateActionScope extends ConsumerStatefulWidget {
  const MobileCreateActionScope({
    super.key,
    required this.lens,
    required this.action,
    required this.child,
    this.changes,
  });

  final WorkspaceLens lens;
  final MobileCreateAction action;
  final List<Object?>? changes;
  final Widget child;

  @override
  ConsumerState<MobileCreateActionScope> createState() =>
      _MobileCreateActionScopeState();
}

class _MobileCreateActionScopeState
    extends ConsumerState<MobileCreateActionScope> {
  late final MobileCreateActionsNotifier _actions;
  final Object _token = Object();
  WorkspaceLens? _registeredLens;
  bool _publishScheduled = false;
  bool _disposed = false;

  @override
  void initState() {
    super.initState();
    _actions = ref.read(mobileCreateActionsProvider.notifier);
    _schedulePublish();
  }

  @override
  void didUpdateWidget(covariant MobileCreateActionScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.lens == widget.lens &&
        listEquals(oldWidget.changes, widget.changes)) {
      return;
    }
    _schedulePublish();
  }

  @override
  void dispose() {
    _disposed = true;
    final lens = _registeredLens;
    if (lens != null) {
      // Deferred: modifying a provider from dispose is forbidden by Riverpod.
      scheduleMicrotask(() => _actions.unregister(lens, _token));
    }
    super.dispose();
  }

  void _schedulePublish() {
    if (_publishScheduled) return;
    _publishScheduled = true;
    // Deferred: modifying a provider during the widget lifecycle build is
    // forbidden by Riverpod.
    scheduleMicrotask(() {
      _publishScheduled = false;
      if (_disposed) return;
      final previous = _registeredLens;
      if (previous != null && previous != widget.lens) {
        _actions.unregister(previous, _token);
      }
      _registeredLens = widget.lens;
      _actions.register(widget.lens, _token, widget.action);
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
