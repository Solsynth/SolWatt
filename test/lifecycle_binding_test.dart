import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:solwatt/core/solwatt_binding.dart';

/// Reproduces `multiview_desktop`'s re-emit of `inactive` from inside the
/// `hidden` observer notification.
class _ReentrantLifecycleObserver with WidgetsBindingObserver {
  _ReentrantLifecycleObserver(this.binding);

  final WidgetsBinding binding;

  @override
  // ignore: invalid_use_of_protected_member
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.hidden) {
      // ignore: invalid_use_of_protected_member
      binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    }
  }
}

class _RecordingLifecycleObserver with WidgetsBindingObserver {
  _RecordingLifecycleObserver(this.states);

  final List<AppLifecycleState> states;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    states.add(state);
  }
}

void main() {
  test('reentrant lifecycle transition keeps observers and listener in sync', () {
    final binding = SolWattBinding();
    final listenerStates = <AppLifecycleState>[];
    final observerStates = <AppLifecycleState>[];
    final errors = <FlutterErrorDetails>[];
    final previousOnError = FlutterError.onError;
    FlutterError.onError = errors.add;

    final reentrant = _ReentrantLifecycleObserver(binding);
    final observer = _RecordingLifecycleObserver(observerStates);
    final listener = AppLifecycleListener(onStateChange: listenerStates.add);
    binding.addObserver(reentrant);
    binding.addObserver(observer);

    addTearDown(() {
      FlutterError.onError = previousOnError;
      binding.removeObserver(reentrant);
      binding.removeObserver(observer);
      listener.dispose();
    });

    // Platform messages: resumed -> inactive -> hidden (re-emits inactive) -> resumed.
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);

    expect(errors, isEmpty);
    expect(
      observerStates,
      const [
        AppLifecycleState.resumed,
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ],
    );
    expect(listenerStates, observerStates);
    expect(binding.lifecycleState, AppLifecycleState.resumed);
  });
}
