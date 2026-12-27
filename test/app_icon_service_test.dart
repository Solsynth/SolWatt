import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:solwatt/core/services/app_icon_service.dart';

const _channel = MethodChannel('dev.solsynth.solarwatt/app_icon');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('reports the alternate icon the runner has active', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
          expect(call.method, 'getIconState');
          return {'supported': true, 'current': AppIconService.legacyIconName};
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_channel, null),
    );

    final state = await AppIconService.instance.getState();
    expect(state?.iconName, AppIconService.legacyIconName);
    expect(state?.isPrimary, isFalse);
    // The surface that shows the icon maps that name to this artwork.
    expect(AppIconService.legacyIconAsset, 'assets/icons/app-icon-legacy.png');
    expect(
      AppIconService.assetFor(AppIconService.legacyIconName),
      'assets/icons/app-icon-legacy.png',
    );
  });

  test('maps unknown alternates to the primary artwork', () {
    expect(
      AppIconService.assetFor('AppIcon-Removed'),
      AppIconService.defaultIconAsset,
    );
    expect(AppIconService.assetFor(null), AppIconService.defaultIconAsset);
  });

  test('reports the primary icon when the runner has none active', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
          return {'supported': true, 'current': null};
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_channel, null),
    );

    final state = await AppIconService.instance.getState();
    expect(state?.isPrimary, isTrue);
    expect(
      AppIconService.assetFor(state?.iconName),
      'assets/icons/app-icon-default.png',
    );
  });

  test('survives a runner that has no icon channel', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null);

    // The channel is answered with MissingPluginException when the host has no
    // runner for it (a test host, or a platform whose runner predates the
    // channel); the caller keeps the primary artwork instead of failing.
    expect(await AppIconService.instance.getState(), isNull);
  });
}
