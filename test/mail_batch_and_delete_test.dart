import 'dart:convert';
import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart' as mui;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:solar_network_sdk/solar_network_sdk.dart';

import 'package:solwatt/mail/mail_address_suggestion.dart';
import 'package:solwatt/mail/mail_screen.dart';
import 'package:solwatt/mail/mail_settings_page.dart';
import 'package:solwatt/main.dart';
import 'package:solwatt/network.dart';

const _mailbox = MailMailbox(
  id: 'mb-1',
  accountId: 'acc-1',
  workspaceId: 'ws-1',
  address: 'work@example.com',
  name: 'Work',
  isDefault: true,
  isVerified: true,
);

MailThread _thread(String id) => MailThread(
  id: 'thread-$id',
  mailboxId: 'mb-1',
  subject: 'Subject $id',
  messageCount: 1,
  unreadCount: 0,
  participants: const ['alice@example.com'],
  latestMessage: MailEmail(
    id: id,
    mailboxId: 'mb-1',
    threadId: 'thread-$id',
    subject: 'Subject $id',
    body: 'Body',
    contentType: 'text/plain',
    isDraft: false,
    folder: 'inbox',
    from: const MailRecipient(address: 'alice@example.com', name: 'Alice'),
    createdAt: DateTime(2026, 9, 25, 10),
  ),
  latestAt: DateTime(2026, 9, 25, 10),
);

class _RecordingMailClient extends WattEngineClient {
  _RecordingMailClient()
    : super(SolarNetworkAuthenticator(FlutterSecureStorage()));

  final deletedMailboxes = <String>[];
  final batchCalls =
      <
        ({
          String action,
          String? folder,
          List<String> threadIds,
          bool selectAll,
          String? mailboxId,
          String? sourceFolder,
        })
      >[];

  @override
  Future<void> deleteMailbox(String mailboxId) async {
    deletedMailboxes.add(mailboxId);
  }

  @override
  Future<int> batchEmails({
    required String action,
    String? folder,
    List<String> emailIds = const [],
    List<String> threadIds = const [],
    bool selectAll = false,
    String? mailboxId,
    String? sourceFolder,
    String? q,
    String? status,
    bool? isFlagged,
    String? from,
    String? to,
    bool? hasAttachments,
  }) async {
    batchCalls.add((
      action: action,
      folder: folder,
      threadIds: threadIds,
      selectAll: selectAll,
      mailboxId: mailboxId,
      sourceFolder: sourceFolder,
    ));
    return selectAll ? 42 : threadIds.length;
  }
}

class _SyncAssetLoader extends AssetLoader {
  const _SyncAssetLoader();

  @override
  Future<Map<String, dynamic>?> load(String path, Locale locale) {
    final file = File('$path/en-US.json');
    return SynchronousFuture(
      jsonDecode(file.readAsStringSync()) as Map<String, dynamic>,
    );
  }
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await EasyLocalization.ensureInitialized();
  });

  testWidgets(
    'mail across-pages select all uses batch API and settings deletes mailbox',
    (tester) async {
      final client = _RecordingMailClient();
      final threads = [_thread('e-1'), _thread('e-2')];
      final showSettings = ValueNotifier<bool>(false);
      addTearDown(showSettings.dispose);

      tester.view.physicalSize = const Size(420, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            wattEngineClientProvider.overrideWithValue(client),
            mailboxesProvider.overrideWith((ref) async => const [_mailbox]),
            mailHostProvider.overrideWith((ref) async => 'example.com'),
            mailboxUnreadCountsProvider.overrideWith(
              (ref) async => const {'mb-1': 0},
            ),
            mailSenderIndexProvider.overrideWith(
              (ref) async => const <String, MailAddressSuggestion>{},
            ),
            threadsProvider.overrideWith(
              (ref, query) async => PaginatedResult<MailThread>(
                items: threads,
                totalCount: 42,
              ),
            ),
            mailNotificationSettingsProvider.overrideWith(
              (ref) async => const MailNotificationSettings(
                accountId: 'acc-1',
                highlight: true,
                summarize: false,
              ),
            ),
            mailCredentialsProvider.overrideWith(
              (ref) async => const <MailCredential>[],
            ),
            mailBlockRulesProvider.overrideWith(
              (ref) async => const <MailBlockRule>[],
            ),
            mailboxQuotaProvider.overrideWith(
              (ref, id) async => const MailboxQuota(
                workspaceId: 'ws-1',
                usedBytes: 0,
                limitBytes: 1024,
                remainingBytes: 1024,
              ),
            ),
            mailboxAliasesProvider.overrideWith(
              (ref, id) async => const <MailAlias>[],
            ),
            mailboxForwardingsProvider.overrideWith(
              (ref, id) async => const <MailForwarding>[],
            ),
          ],
          child: EasyLocalization(
            supportedLocales: const [Locale('en', 'US'), Locale('zh', 'CN')],
            path: 'assets/i18n',
            assetLoader: const _SyncAssetLoader(),
            fallbackLocale: const Locale('en', 'US'),
            startLocale: const Locale('en', 'US'),
            useFallbackTranslations: true,
            child: Builder(
              builder: (context) => MaterialApp(
                locale: context.locale,
                supportedLocales: context.supportedLocales,
                localizationsDelegates: [
                  ...context.localizationDelegates,
                  ...mui.GlobalMaterialLocalizations.delegates,
                ],
                builder: (context, child) => Overlay(
                  key: globalOverlay,
                  initialEntries: [
                    OverlayEntry(
                      builder: (_) => child ?? const SizedBox.shrink(),
                    ),
                  ],
                ),
                home: ValueListenableBuilder<bool>(
                  valueListenable: showSettings,
                  builder: (_, settings, _) => Scaffold(
                    body: settings
                        ? const MailSettingsPage()
                        : const MailListPage(),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pumpAndSettle();

      // 1. Enter selection mode and select all loaded items.
      await tester.tap(find.byIcon(Symbols.select_check_box));
      await tester.pumpAndSettle();
      await tester.tap(find.text('selectAll'.tr()));
      await tester.pumpAndSettle();

      // Extra button appears because totalCount (42) > loaded (2).
      final acrossPagesBtn = find.byKey(
        const ValueKey('mail-select-all-across-pages'),
      );
      expect(acrossPagesBtn, findsOneWidget);
      await tester.tap(acrossPagesBtn);
      await tester.pumpAndSettle();
      expect(
        find.text('allPagesSelected'.tr(namedArgs: {'total': '42'})),
        findsOneWidget,
      );

      // Delete triggers batch API with selectAll: true.
      await tester.tap(find.byKey(const ValueKey('mail-selection-delete')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'delete'.tr()));
      await tester.pumpAndSettle();

      expect(client.batchCalls, hasLength(1));
      expect(client.batchCalls.single.action, 'delete');
      expect(client.batchCalls.single.selectAll, isTrue);
      expect(client.batchCalls.single.mailboxId, 'mb-1');
      expect(client.batchCalls.single.sourceFolder, 'inbox');
      expect(client.batchCalls.single.threadIds, isEmpty);

      // 2. Switch to MailSettingsPage and delete the mailbox.
      showSettings.value = true;
      await tester.pumpAndSettle();

      final deleteBtn = find.byKey(const ValueKey('delete-mailbox-button'));
      await tester.scrollUntilVisible(
        deleteBtn,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(deleteBtn);
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(TextButton, 'delete'.tr()).last);
      await tester.pumpAndSettle();

      expect(client.deletedMailboxes, ['mb-1']);
    },
  );
}
