import 'package:solwatt/core/multiview/multiview.dart';

/// Cleanup hooks for secondary native windows.
///
/// Features that open a window register a callback here when they need to
/// release something when the OS window goes away — a docked player, a
/// subscription, a cached document. The observer calls it once per closed
/// view so no feature has to poll the window list.
class SecondaryWindowRegistry {
  final Map<int, List<void Function()>> _handlers = {};

  /// Registers [onClosed] for [viewId]. Calling it again for the same view
  /// adds another handler; pair it with [unregister] from `dispose` when the
  /// widget outlives a single window lifetime.
  void register(int viewId, void Function() onClosed) {
    _handlers.putIfAbsent(viewId, () => []).add(onClosed);
  }

  /// Removes a specific [onClosed] handler for [viewId].
  void unregister(int viewId, void Function() onClosed) {
    final handlers = _handlers[viewId];
    if (handlers == null) return;
    handlers.remove(onClosed);
    if (handlers.isEmpty) _handlers.remove(viewId);
  }

  /// Drops every handler for [viewId] and runs them once.
  void handleClosed(int viewId) {
    final handlers = _handlers.remove(viewId);
    if (handlers == null) return;
    for (final handler in handlers) {
      try {
        handler();
      } catch (_) {
        // A cleanup hook must never take the window observer down.
      }
    }
  }
}

final secondaryWindowRegistry = SecondaryWindowRegistry();

/// Routes native window lifecycle events back to the features that own
/// secondary windows.
class SolWattWindowObserver extends WindowObserver {
  @override
  void onWindowClosed(int viewId) {
    secondaryWindowRegistry.handleClosed(viewId);
  }
}

final List<WindowObserver> appWindowObservers = [SolWattWindowObserver()];
