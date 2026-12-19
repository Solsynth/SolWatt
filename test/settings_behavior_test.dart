import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:solwatt/core/config.dart';
import 'package:solwatt/settings/app_settings_page.dart';
import 'package:solwatt/theme.dart';
import 'package:material_ui/material_ui.dart' as mui;

void main() {
  testWidgets('theme mode and accent persist and drive the app theme', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await EasyLocalization.ensureInitialized();
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1.0;
    final prefs = await SharedPreferences.getInstance();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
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
                // material_ui fork widgets read their own
                // MaterialLocalizations type; register its delegates.
                ...mui.GlobalMaterialLocalizations.delegates,
              ],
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

    expect(
      tester
          .widget<DropdownButton<ThemeMode>>(
            find.byType(DropdownButton<ThemeMode>),
          )
          .value,
      ThemeMode.system,
    );
    // Switch to dark.
    await tester.tap(find.byType(DropdownButton<ThemeMode>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dark').last);
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<DropdownButton<ThemeMode>>(
            find.byType(DropdownButton<ThemeMode>),
          )
          .value,
      ThemeMode.dark,
    );
    expect(prefs.getString('app_theme_mode'), 'dark');

    // Accent: tap the sky dot and confirm persistence.
    final sky = kAccentColorOptions[1].toARGB32();
    final skyDot = find.byWidgetPredicate((w) {
      if (w is! Container) return false;
      final decoration = w.decoration;
      return decoration is BoxDecoration &&
          decoration.color == kAccentColorOptions[1];
    });
    expect(skyDot, findsOneWidget);
    await tester.tap(skyDot);
    await tester.pumpAndSettle();
    expect(prefs.getInt('app_accent_color'), sky);

    // Custom accent: invalid hex blocks Apply, valid hex persists.
    await tester.tap(find.byTooltip('Custom color'));
    await tester.pumpAndSettle();
    final hexField = find.byType(TextField);
    expect(hexField, findsOneWidget);
    await tester.enterText(hexField, '#12');
    await tester.pump();
    expect(
      find.text('Enter a 6-digit hex color, like #0EA5E9.'),
      findsOneWidget,
    );
    final applyButton = find.widgetWithText(FilledButton, 'Apply');
    expect(tester.widget<FilledButton>(applyButton).onPressed, isNull);

    await tester.enterText(hexField, '#123456');
    await tester.pump();
    expect(tester.widget<FilledButton>(applyButton).onPressed, isNotNull);
    await tester.tap(applyButton);
    await tester.pumpAndSettle();
    expect(prefs.getInt('app_accent_color'), 0xFF123456);
  });
}
