import 'package:dio/dio.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart' as mui;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:solar_network_sdk/solar_network_sdk.dart';

import 'package:solwatt/core/config.dart';
import 'package:solwatt/main.dart';
import 'package:solwatt/network.dart';
import 'package:solwatt/push/push_service.dart';
import 'package:solwatt/settings/app_settings_page.dart';

class _PushApiInterceptor extends Interceptor {
  _PushApiInterceptor() : subscriptions = [_subscription];

  static final _subscription = <String, dynamic>{
    'id': 'sub-1',
    'account_id': 'acc-1',
    'app_id': kNotificationTenantAppId,
    'device_id': 'device-1',
    'device_token': 'tok-1',
    'device_name': 'Test Mac',
    'provider': SnNotificationPushSubscriptionProvider.fcm.value,
    'is_activated': true,
    'last_used_at': null,
    'created_at': '2026-01-01T00:00:00.000Z',
    'updated_at': '2026-01-01T00:00:00.000Z',
  };

  List<Map<String, dynamic>> subscriptions;
  final requests = <RequestOptions>[];

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    requests.add(options);
    if (options.method == 'GET' &&
        options.path.endsWith('/notifications/subscription')) {
      handler.resolve(
        Response<dynamic>(
          requestOptions: options,
          statusCode: 200,
          data: subscriptions,
        ),
      );
      return;
    }
    if (options.method == 'DELETE' &&
        options.path.contains('/notifications/subscription/')) {
      subscriptions = [
        for (final subscription in subscriptions)
          if (!options.path.endsWith('/${subscription['id']}')) subscription,
      ];
      handler.resolve(
        Response<dynamic>(requestOptions: options, statusCode: 200, data: {}),
      );
      return;
    }
    handler.resolve(
      Response<dynamic>(requestOptions: options, statusCode: 200, data: {}),
    );
  }
}

void main() {
  testWidgets('settings lists and removes SolWatt push subscriptions', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await EasyLocalization.ensureInitialized();
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1.0;
    final prefs = await SharedPreferences.getInstance();

    final interceptor = _PushApiInterceptor();
    final client = SolarNetworkClient.fromDio(
      Dio(BaseOptions(baseUrl: 'https://example.com'))
        ..interceptors.add(interceptor),
    );
    final service = SolWattPushService(
      clientProvider: () => client,
      onNotification: () {},
    );
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        authSessionProvider.overrideWith(
          (ref) async => const OAuthSession(accessToken: 'token'),
        ),
        solarNetworkClientProvider.overrideWithValue(client),
        solWattPushProvider.overrideWithValue(service),
      ],
    );
    addTearDown(container.dispose);
    container
        .read(solWattPushStatusProvider.notifier)
        .set(SolWattPushRegistrationStatus.registered);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: EasyLocalization(
          supportedLocales: const [Locale('en', 'US'), Locale('zh', 'CN')],
          path: 'assets/i18n',
          fallbackLocale: const Locale('en', 'US'),
          useFallbackTranslations: true,
          child: Builder(
            builder: (context) => MaterialApp(
              locale: context.locale,
              supportedLocales: context.supportedLocales,
              localizationsDelegates: [
                ...context.localizationDelegates,
                ...mui.GlobalMaterialLocalizations.delegates,
              ],
              builder: (context, child) => Stack(
                children: [
                  child ?? const SizedBox.shrink(),
                  Positioned.fill(
                    child: Overlay(
                      key: globalOverlay,
                      initialEntries: [
                        OverlayEntry(builder: (_) => const SizedBox.shrink()),
                      ],
                    ),
                  ),
                ],
              ),
              home: const Scaffold(body: AppSettingsHomePage()),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // EasyLocalization loads its JSON through rootBundle, which completes on
    // the real event loop rather than the fake test clock.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Push notifications'), findsOneWidget);
    expect(
      find.text('This device is registered for SolWatt notifications.'),
      findsOneWidget,
    );

    await tester.tap(find.text('Registered devices'));
    await tester.pumpAndSettle();

    final listRequest = interceptor.requests.firstWhere(
      (request) =>
          request.method == 'GET' &&
          request.path.endsWith('/notifications/subscription'),
    );
    expect(listRequest.queryParameters['app'], kNotificationTenantAppId);
    expect(find.text('Firebase Cloud Messaging'), findsOneWidget);
    expect(find.textContaining('Test Mac'), findsOneWidget);
    expect(find.textContaining('Active'), findsOneWidget);

    await tester.tap(find.text('Firebase Cloud Messaging'));
    await tester.pumpAndSettle();
    expect(find.text('Push subscription'), findsOneWidget);
    expect(find.text('Test Mac'), findsOneWidget);
    expect(find.text('device-1'), findsOneWidget);

    await tester.tap(find.text('Remove subscription'));
    await tester.pumpAndSettle();
    expect(
      find.text('Remove this device from SolWatt push notifications?'),
      findsOneWidget,
    );
    await tester.tap(find.widgetWithText(TextButton, 'Remove subscription'));
    await tester.pumpAndSettle();

    expect(
      interceptor.requests.where(
        (request) =>
            request.method == 'DELETE' &&
            request.path.endsWith('/notifications/subscription/sub-1'),
      ),
      hasLength(1),
    );
    expect(
      find.text('No SolWatt push subscriptions are registered.'),
      findsOneWidget,
    );
  });
}
