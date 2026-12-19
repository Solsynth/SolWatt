import 'package:flutter/widgets.dart';

/// Application binding that serializes reentrant lifecycle notifications.
///
/// `multiview_desktop` re-emits `AppLifecycleState.inactive` from its
/// `didChangeAppLifecycleState` while `WidgetsBinding` is still dispatching
/// `hidden`, so frames stay enabled when only the anchor window is hidden.
/// That nested `handleAppLifecycleStateChanged` runs the observer loop again
/// immediately. Observers registered after `multiview_desktop` receive the
/// nested `inactive` first and then the outer, stale `hidden`, leaving their
/// own state at `hidden` while the binding's state is `inactive`. The next
/// `resumed` platform message then reaches `AppLifecycleListener` as
/// `hidden -> resumed`, which asserts in debug builds.
///
/// Deferring a reentrant state change until the current observer dispatch
/// finishes keeps every observer and the binding on the same sequence
/// (`hidden` then `inactive`) without changing what either sees.
class SolWattBinding extends WidgetsFlutterBinding {
  bool _dispatchingLifecycle = false;
  final List<AppLifecycleState> _queuedLifecycleStates = [];

  @override
  void handleAppLifecycleStateChanged(AppLifecycleState state) {
    if (_dispatchingLifecycle) {
      _queuedLifecycleStates.add(state);
      return;
    }
    _dispatchingLifecycle = true;
    try {
      super.handleAppLifecycleStateChanged(state);
      while (_queuedLifecycleStates.isNotEmpty) {
        super.handleAppLifecycleStateChanged(
          _queuedLifecycleStates.removeAt(0),
        );
      }
    } finally {
      _dispatchingLifecycle = false;
      _queuedLifecycleStates.clear();
    }
  }
}
