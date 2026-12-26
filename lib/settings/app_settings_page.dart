import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:island_ui_foundation/island_ui_foundation.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:solar_network_sdk/solar_network_sdk.dart';
import 'package:solsynth_express/solsynth_express.dart';

import 'package:solwatt/core/config.dart';
import 'package:solwatt/core/services/app_icon_service.dart';
import 'package:solwatt/network.dart';
import 'package:solwatt/push/push_service.dart';
import 'package:solwatt/route.dart';
import 'package:solwatt/shared/widgets/alert.dart';
import 'package:solwatt/theme.dart';
import 'package:solwatt/ui/page_scaffold.dart';

/// Tile padding for settings rows, matching Solian's settings list so leading
/// icons sit comfortably clear of the tonal island edge.
const _kSettingsTilePadding = EdgeInsets.symmetric(
  horizontal: SolSpace.xl,
  vertical: SolSpace.xs,
);

/// Leading width the theme gives every settings tile
/// (`ListTileThemeData.minLeadingWidth`). ListTile reserves this even for a
/// 24px icon, so anything stacked below a row's title must start after it plus
/// the default 16px title gap to stay aligned with the title column.
const _kSettingsLeadingWidth = 40.0;
const _kSettingsTitleIndent =
    SolSpace.xl + _kSettingsLeadingWidth + SolSpace.lg;

/// Settings tab host: the settings list is the tab's root and About pushes on
/// top of it, so opening About keeps the shell and comes back to the list.
@RoutePage()
class AppSettingsPage extends StatelessWidget {
  const AppSettingsPage({super.key});

  @override
  Widget build(BuildContext context) => const AutoRouter();
}

/// App-wide preferences: display language, appearance (theme mode, accent
/// color, and app icon), update checks, and About.
///
/// Preferences persist in SharedPreferences and apply app-wide; the app icon
/// choice is stored by the iOS/macOS runner.
@RoutePage()
class AppSettingsHomePage extends ConsumerWidget {
  const AppSettingsHomePage({super.key});

  static String languageDisplayName(BuildContext context, Locale locale) {
    // Show each language in its own name so the choice reads identically in
    // both locales.
    return switch ('${locale.languageCode}-${locale.countryCode}') {
      // Short enough to sit inside the row's pill at a phone width, the way
      // Solian names it; the dropdown is a control, not a paragraph.
      'en-US' => 'English (US)',
      'zh-CN' => '简体中文',
      _ => locale.toString(),
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(appThemeModeProvider);
    final accent = ref.watch(appAccentColorProvider);
    final customAccent = accent == null ? null : Color(accent);
    final hasCustomAccent =
        accent != null &&
        !kAccentColorOptions.any((color) => color.toARGB32() == accent);

    return PageScaffold(
      title: 'settings'.tr(),
      subtitle: 'settingsSubtitle'.tr(),
      maxContentWidth: 720,
      // The bottom bar already names the place, so a phone spends no row on
      // a title; the settings list starts at the top.
      showAppBar: isWideScreen(context),
      child: ListView(
        // The phone's floating navigation overlays the page, so the list
        // reserves clearance to keep the last rows comfortably reachable.
        padding: EdgeInsets.only(
          bottom: MediaQuery.paddingOf(context).bottom + SolSpace.xxl,
        ),
        children: [
          IslandSection(
            title: 'settingsLanguageSection'.tr(),
            children: [
              ListTile(
                contentPadding: _kSettingsTilePadding,
                leading: const Icon(Symbols.translate),
                title: Text('settingsDisplayLanguage'.tr()),
                trailing: _SettingsDropdown<Locale?>(
                  value: context.locale,
                  items: [
                    for (final locale in context.supportedLocales)
                      DropdownMenuItem<Locale?>(
                        value: locale,
                        child: _DropdownOptionLabel(
                          AppSettingsHomePage.languageDisplayName(
                            context,
                            locale,
                          ),
                        ),
                      ),
                    DropdownMenuItem<Locale?>(
                      value: null,
                      child: _DropdownOptionLabel(
                        'settingsLanguageSystem'.tr(),
                      ),
                    ),
                  ],
                  onChanged: (value) {
                    if (value == null) {
                      context.resetLocale();
                    } else {
                      context.setLocale(value);
                    }
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: SolSpace.xl),
          IslandSection(
            title: 'settingsAppearanceSection'.tr(),
            children: [
              ListTile(
                contentPadding: _kSettingsTilePadding,
                leading: const Icon(Symbols.dark_mode),
                title: Text('settingsThemeMode'.tr()),
                trailing: _SettingsDropdown<ThemeMode>(
                  value: themeMode,
                  items: [
                    DropdownMenuItem(
                      value: ThemeMode.system,
                      child: _DropdownOptionLabel(
                        'settingsThemeModeSystem'.tr(),
                      ),
                    ),
                    DropdownMenuItem(
                      value: ThemeMode.light,
                      child: _DropdownOptionLabel(
                        'settingsThemeModeLight'.tr(),
                      ),
                    ),
                    DropdownMenuItem(
                      value: ThemeMode.dark,
                      child: _DropdownOptionLabel('settingsThemeModeDark'.tr()),
                    ),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      ref.read(appThemeModeProvider.notifier).set(value);
                    }
                  },
                ),
              ),
              ListTile(
                contentPadding: _kSettingsTilePadding,
                leading: const Icon(Symbols.palette),
                title: Text('settingsAccentColor'.tr()),
                subtitle: Text('settingsAccentColorDescription'.tr()),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  _kSettingsTitleIndent,
                  0,
                  SolSpace.xl,
                  SolSpace.lg,
                ),
                child: Wrap(
                  spacing: SolSpace.md,
                  runSpacing: SolSpace.md,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    for (final color in kAccentColorOptions)
                      Builder(
                        builder: (context) {
                          final selected =
                              accent == color.toARGB32() ||
                              (accent == null && color == kSolWattSeedColor);
                          return _AccentDot(
                            color: color,
                            selected: selected,
                            onTap: () => ref
                                .read(appAccentColorProvider.notifier)
                                .set(selected ? null : color),
                          );
                        },
                      ),
                    _CustomAccentDot(
                      color: hasCustomAccent ? customAccent : null,
                      selected: hasCustomAccent,
                      tooltip: 'settingsAccentCustomColor'.tr(),
                      onTap: () => _pickCustomAccent(context, ref, accent),
                    ),
                  ],
                ),
              ),
              if (AppIconService.instance.isSupported)
                ListTile(
                  contentPadding: _kSettingsTilePadding,
                  leading: const Icon(Symbols.app_shortcut),
                  title: Text('settingsAppIconStyle'.tr()),
                  subtitle: Text('settingsAppIconDescription'.tr()),
                  trailing: const Icon(Symbols.chevron_right),
                  onTap: () => showModalBottomSheet(
                    context: context,
                    useRootNavigator: true,
                    isScrollControlled: true,
                    useSafeArea: true,
                    builder: (_) => const _AppIconSheet(),
                  ),
                ),
            ],
          ),
          const SizedBox(height: SolSpace.xl),
          const _UpdatesSection(),
          const SizedBox(height: SolSpace.xl),
          const _PushNotificationsSection(),
          const SizedBox(height: SolSpace.xl),
          IslandSection(
            title: 'about'.tr(),
            children: [
              ListTile(
                contentPadding: _kSettingsTilePadding,
                leading: const Icon(Symbols.info),
                title: Text('appName'.tr()),
                subtitle: Text('aboutSubtitle'.tr()),
                trailing: const Icon(Symbols.chevron_right),
                onTap: () => context.router.push(const AboutRoute()),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Tonal pill wrapper around [DropdownButton] so inline pickers sit cleanly
/// inside Island rows without raw Material underlines.
///
/// The pill is a control, not a label: it keeps a bounded width so a long
/// choice cannot squeeze the row's title into a letter-per-line column, and
/// its own label ellipsizes instead.
class _SettingsDropdown<T> extends StatelessWidget {
  const _SettingsDropdown({
    required this.value,
    required this.items,
    required this.onChanged,
  });

  final T value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?> onChanged;

  /// Widest a pill may get. Solian's settings pills are 140–160px; 140 keeps
  /// room for labels like "Follow system" while still leaving the row's title
  /// two comfortable lines at a phone width.
  static const double _maxWidth = 140;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: _maxWidth),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(SolRadius.sm),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: SolSpace.md,
            vertical: SolSpace.xs,
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<T>(
              value: value,
              items: items,
              onChanged: onChanged,
              isDense: true,
              // The pill has a bounded width, so let the selected label take
              // what is left after the chevron instead of asking for its full
              // intrinsic width and pushing the chevron out of the pill.
              isExpanded: true,
              // The menu may be wider than the pill so the full choice stays
              // readable even when the button has to ellipsize.
              menuWidth: 200,
              borderRadius: BorderRadius.circular(SolRadius.sm),
              dropdownColor: scheme.surfaceContainerHigh,
              style: text.bodyMedium?.copyWith(
                color: scheme.onSurface,
                fontWeight: FontWeight.w600,
              ),
              icon: Padding(
                padding: const EdgeInsets.only(left: SolSpace.xs),
                child: Icon(
                  Symbols.expand_more,
                  size: 18,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One choice inside a [_SettingsDropdown]: a single line that ellipsizes
/// rather than wrapping the pill taller than the row.
class _DropdownOptionLabel extends StatelessWidget {
  const _DropdownOptionLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) =>
      Text(label, maxLines: 1, overflow: TextOverflow.ellipsis);
}

/// Update checks against the Solsynth Express distribution service: the launch
/// check switch, release channel picker, newest published release (opens the
/// release sheet), and cleanup of temporary installer artifacts.
class _UpdatesSection extends HookConsumerWidget {
  const _UpdatesSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final updateChecksEnabled = ref.watch(updateChecksEnabledProvider);
    final updateChannel = ref.watch(updateChannelProvider);
    final latestReleaseRefreshNonce = useState(0);
    final updateService = useMemoized(
      () => UpdateService(
        channel: updateChannel,
        productId: kDistributionProductId,
        enabled: updateChecksEnabled,
      ),
      [updateChannel, updateChecksEnabled],
    );
    final latestRelease = useFuture(
      useMemoized(() => updateService.fetchLatestRelease(), [
        latestReleaseRefreshNonce.value,
        updateService,
      ]),
    );
    final remoteChannels = useFuture(
      useMemoized(
        () => UpdateService(productId: kDistributionProductId).fetchChannels(),
        const [],
      ),
    );

    final availableChannels =
        remoteChannels.data ?? const <DistributionChannel>[];
    // The stored channel stays selectable even when the service does not
    // report it, so the dropdown never renders without its own value.
    final channelNames = <String>{
      kDefaultUpdateChannel,
      updateChannel,
      ...availableChannels.map((channel) => channel.name),
    }.toList();

    String channelLabel(String name) {
      for (final channel in availableChannels) {
        if (channel.name == name) return channel.label();
      }
      return name;
    }

    final isFetchingRelease =
        latestRelease.connectionState == ConnectionState.waiting;

    return IslandSection(
      title: 'settingsUpdatesSection'.tr(),
      trailing: IconButton(
        visualDensity: VisualDensity.compact,
        icon: const Icon(Symbols.refresh, size: 18),
        tooltip: 'refresh'.tr(),
        onPressed: isFetchingRelease
            ? null
            : () => latestReleaseRefreshNonce.value++,
      ),
      children: [
        ListTile(
          contentPadding: _kSettingsTilePadding,
          leading: const Icon(Symbols.update),
          title: Text('settingsCheckForUpdates'.tr()),
          subtitle: Text('settingsCheckForUpdatesHelper'.tr()),
          trailing: Switch(
            value: updateChecksEnabled,
            onChanged: (value) => ref
                .read(updateChecksEnabledProvider.notifier)
                .setEnabled(value),
          ),
          // Manual checks run even while the launch check is switched off.
          onTap: () async {
            await UpdateService(
              channel: updateChannel,
              productId: kDistributionProductId,
              enabled: true,
            ).checkForUpdates(context);
          },
        ),
        ListTile(
          contentPadding: _kSettingsTilePadding,
          leading: const Icon(Symbols.tune),
          title: Text('settingsReleaseChannel'.tr()),
          subtitle: remoteChannels.connectionState == ConnectionState.waiting
              ? Text('settingsReleaseChannelFetching'.tr())
              : remoteChannels.hasError
              ? Text('settingsReleaseChannelFetchFailed'.tr())
              : null,
          trailing: _SettingsDropdown<String>(
            value: updateChannel,
            items: [
              for (final name in channelNames)
                DropdownMenuItem(
                  value: name,
                  child: _DropdownOptionLabel(channelLabel(name)),
                ),
            ],
            onChanged: (value) {
              if (value != null) {
                ref.read(updateChannelProvider.notifier).setChannel(value);
              }
            },
          ),
        ),
        ListTile(
          contentPadding: _kSettingsTilePadding,
          leading: const Icon(Symbols.cloud_download),
          title: Text('settingsLatestRelease'.tr()),
          subtitle: isFetchingRelease
              ? Text('settingsLatestReleaseLoading'.tr())
              : latestRelease.hasError
              ? Text('settingsLatestReleaseUnavailable'.tr())
              : Text(
                  '${'settingsLatestReleaseValue'.tr()}: '
                  '${latestRelease.data?.tagName ?? '-'}',
                ),
          trailing: const Icon(Symbols.chevron_right),
          onTap: latestRelease.data == null
              ? null
              : () =>
                    updateService.showUpdateSheet(context, latestRelease.data!),
        ),
        ListTile(
          contentPadding: _kSettingsTilePadding,
          leading: const Icon(Symbols.cleaning_services),
          title: Text('settingsCleanPreviousUpdates'.tr()),
          subtitle: Text('settingsCleanPreviousUpdatesHelper'.tr()),
          trailing: const Icon(Symbols.chevron_right),
          onTap: () async {
            final cleaned = await UpdateService()
                .cleanupPreviousUpdateArtifacts();
            if (!context.mounted) return;
            showSnackBar(
              cleaned == 0
                  ? 'settingsCleanPreviousUpdatesNone'.tr()
                  : 'settingsCleanPreviousUpdatesDone'.tr(args: ['$cleaned']),
            );
          },
        ),
      ],
    );
  }
}

/// Push registration status for this device and the account's registered
/// devices, mirroring MaidKit's push settings section.
class _PushNotificationsSection extends ConsumerWidget {
  const _PushNotificationsSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(solWattPushStatusProvider);
    final canManage =
        status != SolWattPushRegistrationStatus.notSignedIn &&
        status != SolWattPushRegistrationStatus.unsupported &&
        status != SolWattPushRegistrationStatus.unavailable;
    return IslandSection(
      title: 'settingsPushNotifications'.tr(),
      children: [
        const _PushStatusTile(),
        ListTile(
          contentPadding: _kSettingsTilePadding,
          leading: const Icon(Symbols.cell_tower),
          title: Text('settingsPushSubscriptions'.tr()),
          subtitle: Text('settingsPushSubscriptionsHint'.tr()),
          trailing: const Icon(Symbols.chevron_right),
          enabled: canManage,
          onTap: !canManage
              ? null
              : () => showModalBottomSheet<void>(
                  context: context,
                  useRootNavigator: true,
                  isScrollControlled: true,
                  useSafeArea: true,
                  builder: (_) => const _PushSubscriptionsSheet(),
                ),
        ),
      ],
    );
  }
}

class _PushStatusTile extends ConsumerWidget {
  const _PushStatusTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(solWattPushStatusProvider);
    final colors = Theme.of(context).colorScheme;
    final (icon, color, messageKey, canRetry) = switch (status) {
      SolWattPushRegistrationStatus.registered => (
        Symbols.notifications_active,
        colors.primary,
        'settingsPushStatusRegistered',
        true,
      ),
      SolWattPushRegistrationStatus.registering => (
        Symbols.sync,
        colors.primary,
        'settingsPushStatusRegistering',
        false,
      ),
      SolWattPushRegistrationStatus.waitingForToken => (
        Symbols.hourglass_top,
        colors.tertiary,
        'settingsPushStatusWaitingForToken',
        true,
      ),
      SolWattPushRegistrationStatus.notRegistered => (
        Symbols.notifications_none,
        colors.onSurfaceVariant,
        'settingsPushStatusNotRegistered',
        true,
      ),
      SolWattPushRegistrationStatus.notSignedIn => (
        Symbols.person_off,
        colors.onSurfaceVariant,
        'settingsPushStatusNotSignedIn',
        false,
      ),
      SolWattPushRegistrationStatus.unavailable => (
        Symbols.notifications_off,
        colors.onSurfaceVariant,
        'settingsPushStatusUnavailable',
        false,
      ),
      SolWattPushRegistrationStatus.unsupported => (
        Symbols.block,
        colors.onSurfaceVariant,
        'settingsPushStatusUnsupported',
        false,
      ),
      SolWattPushRegistrationStatus.failed => (
        Symbols.error_outline,
        colors.error,
        'settingsPushStatusFailed',
        true,
      ),
      SolWattPushRegistrationStatus.unknown => (
        Symbols.notifications_none,
        colors.onSurfaceVariant,
        'settingsPushStatusUnknown',
        false,
      ),
    };

    return ListTile(
      contentPadding: _kSettingsTilePadding,
      leading: Icon(icon, color: color),
      title: Text('settingsPushRegistration'.tr()),
      subtitle: Text(messageKey.tr()),
      trailing: canRetry
          ? TextButton(
              onPressed: () => unawaited(
                ref
                    .read(solWattPushProvider)
                    .subscribe(
                      force: status == SolWattPushRegistrationStatus.registered,
                    )
                    .catchError((_) {}),
              ),
              child: Text('settingsPushRetry'.tr()),
            )
          : null,
    );
  }
}

class _PushSubscriptionsSheet extends ConsumerWidget {
  const _PushSubscriptionsSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final subscriptions = ref.watch(solWattPushSubscriptionsProvider);
    return SheetScaffold(
      titleText: 'settingsPushSubscriptions'.tr(),
      heightFactor: 0.65,
      child: subscriptions.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => _PushSheetError(
          error: error,
          onRetry: () => ref.invalidate(solWattPushSubscriptionsProvider),
        ),
        data: (items) => items.isEmpty
            ? ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                children: [Text('settingsPushSubscriptionsEmpty'.tr())],
              )
            : ListView.builder(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                itemCount: items.length,
                itemBuilder: (context, index) {
                  final subscription = items[index];
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(
                      backgroundColor: Theme.of(
                        context,
                      ).colorScheme.primaryContainer,
                      child: Icon(
                        _pushProviderIcon(subscription.provider),
                        size: 18,
                      ),
                    ),
                    title: Text(_pushProviderLabel(subscription.provider)),
                    subtitle: Text(
                      [
                        if (subscription.deviceName?.isNotEmpty == true)
                          subscription.deviceName!,
                        if (subscription.deviceId.isNotEmpty)
                          subscription.deviceId,
                        subscription.isActivated
                            ? 'settingsPushSubscriptionActive'.tr()
                            : 'settingsPushSubscriptionInactive'.tr(),
                      ].join('\n'),
                    ),
                    trailing: const Icon(Symbols.chevron_right),
                    onTap: () async {
                      final changed = await showModalBottomSheet<bool>(
                        context: context,
                        useRootNavigator: true,
                        isScrollControlled: true,
                        useSafeArea: true,
                        builder: (_) => _PushSubscriptionDetailSheet(
                          subscription: subscription,
                        ),
                      );
                      if (changed == true) {
                        ref.invalidate(solWattPushSubscriptionsProvider);
                      }
                    },
                  );
                },
              ),
      ),
    );
  }
}

class _PushSubscriptionDetailSheet extends HookConsumerWidget {
  const _PushSubscriptionDetailSheet({required this.subscription});

  final SnNotificationPushSubscription subscription;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDeleting = useState(false);
    final colors = Theme.of(context).colorScheme;

    Future<void> deleteSubscription() async {
      final confirmed = await showConfirmAlert(
        'settingsPushSubscriptionDeleteHint'.tr(),
        'settingsPushSubscriptionDelete'.tr(),
        icon: Symbols.delete,
        isDanger: true,
        confirmLabel: 'settingsPushSubscriptionDelete'.tr(),
        cancelLabel: 'cancel'.tr(),
      );
      if (!confirmed || !context.mounted) return;
      isDeleting.value = true;
      try {
        await ref
            .read(solarNetworkClientProvider)
            .notifications
            .deleteSubscription(subscription.id);
        final service = ref.read(solWattPushProvider);
        if (service.registeredToken == subscription.deviceToken) {
          service.markUnsubscribed();
        }
        if (context.mounted) {
          Navigator.pop(context, true);
          showSnackBar('settingsPushSubscriptionDeleted'.tr());
        }
      } catch (error) {
        if (context.mounted) showErrorAlert(error);
      } finally {
        if (context.mounted) isDeleting.value = false;
      }
    }

    return SheetScaffold(
      titleText: 'settingsPushSubscriptionDetail'.tr(),
      heightFactor: 0.5,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  _pushProviderIcon(subscription.provider),
                  size: 32,
                  color: colors.primary,
                ),
                const SizedBox(height: 12),
                Text(
                  _pushProviderLabel(subscription.provider),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                if (subscription.deviceName?.isNotEmpty == true) ...[
                  const SizedBox(height: 4),
                  Text(subscription.deviceName!),
                ],
                if (subscription.deviceId.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    subscription.deviceId,
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: colors.outline),
                  ),
                ],
                const SizedBox(height: 12),
                Row(
                  children: [
                    Icon(
                      subscription.isActivated
                          ? Symbols.check_circle
                          : Symbols.cancel,
                      size: 16,
                      color: subscription.isActivated
                          ? colors.primary
                          : colors.outline,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      subscription.isActivated
                          ? 'settingsPushSubscriptionActive'.tr()
                          : 'settingsPushSubscriptionInactive'.tr(),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: SolSpace.sm),
          ListTile(
            leading: Icon(Symbols.delete, color: colors.error),
            title: Text(
              'settingsPushSubscriptionDelete'.tr(),
              style: TextStyle(color: colors.error),
            ),
            enabled: !isDeleting.value,
            onTap: deleteSubscription,
          ),
        ],
      ),
    );
  }
}

class _PushSheetError extends StatelessWidget {
  const _PushSheetError({required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(error.toString(), textAlign: TextAlign.center),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: onRetry,
              child: Text('settingsPushRetry'.tr()),
            ),
          ],
        ),
      ),
    );
  }
}

String _pushProviderLabel(SnNotificationPushSubscriptionProvider provider) =>
    switch (provider) {
      SnNotificationPushSubscriptionProvider.apple => 'Apple Push (APNs)',
      SnNotificationPushSubscriptionProvider.fcm => 'Firebase Cloud Messaging',
      SnNotificationPushSubscriptionProvider.sop => 'SOP',
      SnNotificationPushSubscriptionProvider.unifiedPush => 'UnifiedPush',
      SnNotificationPushSubscriptionProvider.appk => 'AppK',
    };

IconData _pushProviderIcon(SnNotificationPushSubscriptionProvider provider) =>
    switch (provider) {
      SnNotificationPushSubscriptionProvider.apple => Symbols.phone_iphone,
      SnNotificationPushSubscriptionProvider.fcm => Symbols.android,
      _ => Symbols.notifications,
    };

Future<void> _pickCustomAccent(
  BuildContext context,
  WidgetRef ref,
  int? accent,
) async {
  final picked = await showModalBottomSheet<Color>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _CustomAccentColorSheet(
      initialColor: accent == null ? kSolWattSeedColor : Color(accent),
    ),
  );
  if (picked == null || !context.mounted) return;
  ref.read(appAccentColorProvider.notifier).set(picked);
}

/// Tappable seed-color swatch; tapping the selected dot restores the default.
class _AccentDot extends StatelessWidget {
  const _AccentDot({
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(SolRadius.pill),
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          child: selected
              ? Icon(
                  Symbols.check,
                  size: 20,
                  color: color.computeLuminance() > 0.5
                      ? Colors.black87
                      : Colors.white,
                )
              : null,
        ),
      ),
    );
  }
}

/// Swatch that opens the custom accent sheet. Without a custom accent it
/// shows a spectrum; once one is applied it shows that color with a check and
/// still opens the sheet to adjust it. Restoring the default stays on the
/// active preset dot, matching the presets' toggle behavior.
class _CustomAccentDot extends StatelessWidget {
  const _CustomAccentDot({
    required this.color,
    required this.selected,
    required this.tooltip,
    required this.onTap,
  });

  final Color? color;
  final bool selected;
  final String tooltip;
  final VoidCallback onTap;

  static const _spectrum = SweepGradient(
    colors: [
      Color(0xffef4444),
      Color(0xfff59e0b),
      Color(0xff22c55e),
      Color(0xff06b6d4),
      Color(0xff3b82f6),
      Color(0xffa855f7),
      Color(0xffef4444),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final active = color;
    final foreground = active == null || active.computeLuminance() <= 0.5
        ? Colors.white
        : Colors.black87;
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        selected: selected,
        label: tooltip,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(SolRadius.pill),
          child: Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: active,
              gradient: active == null ? _spectrum : null,
              shape: BoxShape.circle,
            ),
            child: Icon(
              selected ? Symbols.check : Symbols.palette,
              size: 18,
              color: foreground,
            ),
          ),
        ),
      ),
    );
  }
}

/// HSV picker with a hex field; returns the chosen opaque color on Apply.
class _CustomAccentColorSheet extends StatefulWidget {
  const _CustomAccentColorSheet({required this.initialColor});

  final Color initialColor;

  @override
  State<_CustomAccentColorSheet> createState() =>
      _CustomAccentColorSheetState();
}

class _CustomAccentColorSheetState extends State<_CustomAccentColorSheet> {
  static final _hexPattern = RegExp(r'^[0-9a-fA-F]{6}$');

  late HSVColor _hsv;
  late final TextEditingController _hexController;
  String? _hexError;

  @override
  void initState() {
    super.initState();
    _hsv = HSVColor.fromColor(widget.initialColor.withValues(alpha: 1));
    _hexController = TextEditingController(text: _formatHex(_hsv));
  }

  @override
  void dispose() {
    _hexController.dispose();
    super.dispose();
  }

  static String _formatHex(HSVColor hsv) {
    final rgb = hsv.toColor().toARGB32() & 0x00ffffff;
    return '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';
  }

  Color? _parseHex(String raw) {
    final value = raw.trim().replaceFirst('#', '');
    if (!_hexPattern.hasMatch(value)) return null;
    return Color(int.parse('FF$value', radix: 16));
  }

  void _onHexChanged(String raw) {
    final parsed = _parseHex(raw);
    setState(() {
      if (parsed == null) {
        _hexError = 'settingsAccentHexInvalid'.tr();
      } else {
        _hexError = null;
        _hsv = HSVColor.fromColor(parsed);
      }
    });
  }

  void _updateHsv(HSVColor next) {
    setState(() {
      _hsv = next;
      _hexError = null;
      final hex = _formatHex(next);
      _hexController.value = TextEditingValue(
        text: hex,
        selection: TextSelection.collapsed(offset: hex.length),
      );
    });
  }

  Widget _slider({
    required String label,
    required double value,
    required double max,
    required IconData icon,
    required ValueChanged<double> onChanged,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 18, color: scheme.onSurfaceVariant),
            const SizedBox(width: SolSpace.sm),
            Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        Slider(
          value: value.clamp(0.0, max).toDouble(),
          max: max,
          onChanged: onChanged,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final preview = _hsv.toColor();
    final canApply = _hexError == null;

    return SheetScaffold(
      titleText: 'settingsAccentCustomTitle'.tr(),
      heightFactor: 0.72,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          SolSpace.xl,
          SolSpace.sm,
          SolSpace.xl,
          SolSpace.xl,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: preview,
                  shape: BoxShape.circle,
                  border: Border.all(color: scheme.outlineVariant, width: 1),
                ),
              ),
            ),
            const SizedBox(height: SolSpace.lg),
            TextField(
              controller: _hexController,
              decoration: InputDecoration(
                labelText: 'settingsAccentHexLabel'.tr(),
                errorText: _hexError,
                prefixIcon: const Icon(Symbols.tag),
              ),
              textCapitalization: TextCapitalization.characters,
              autocorrect: false,
              enableSuggestions: false,
              onChanged: _onHexChanged,
            ),
            const SizedBox(height: SolSpace.md),
            _slider(
              label: 'settingsAccentHue'.tr(),
              icon: Symbols.colorize,
              value: _hsv.hue,
              max: 360,
              onChanged: (value) => _updateHsv(_hsv.withHue(value)),
            ),
            _slider(
              label: 'settingsAccentSaturation'.tr(),
              icon: Symbols.water_drop,
              value: _hsv.saturation,
              max: 1,
              onChanged: (value) => _updateHsv(_hsv.withSaturation(value)),
            ),
            _slider(
              label: 'settingsAccentBrightness'.tr(),
              icon: Symbols.brightness_6,
              value: _hsv.value,
              max: 1,
              onChanged: (value) => _updateHsv(_hsv.withValue(value)),
            ),
            const SizedBox(height: SolSpace.md),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text('cancel'.tr()),
                  ),
                ),
                const SizedBox(width: SolSpace.md),
                Expanded(
                  child: FilledButton(
                    onPressed: canApply
                        ? () => Navigator.of(context).pop(preview)
                        : null,
                    child: Text('apply'.tr()),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Grid of bundled app icons; picking one asks the platform runner to switch.
/// The default tile passes a `null` name, which restores the primary icon.
class _AppIconSheet extends HookConsumerWidget {
  const _AppIconSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final currentIcon = useState<String?>(null);
    final busy = useState(false);

    useEffect(() {
      AppIconService.instance.getState().then((state) {
        if (state != null) currentIcon.value = state.iconName;
      });
      return null;
    }, []);

    Future<void> select(String? name) async {
      if (busy.value) return;
      busy.value = true;
      final navigator = Navigator.of(context);
      try {
        await AppIconService.instance.setIcon(name);
        currentIcon.value = name;
        if (context.mounted) {
          navigator.pop();
          showSnackBar('settingsAppIconApplied'.tr());
        }
      } catch (err) {
        if (context.mounted) {
          navigator.pop();
          showErrorAlert('settingsAppIconFailed'.tr());
        }
      } finally {
        busy.value = false;
      }
    }

    Widget iconTile({
      required String? name,
      required String asset,
      required String label,
    }) {
      final selected = name == currentIcon.value;
      return InkWell(
        onTap: () => select(name),
        borderRadius: BorderRadius.circular(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: selected
                    ? theme.colorScheme.primaryContainer
                    : theme.colorScheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(18),
              ),
              padding: const EdgeInsets.all(4),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Image.asset(asset, fit: BoxFit.cover),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: selected ? theme.colorScheme.primary : null,
                fontWeight: selected ? FontWeight.w600 : null,
              ),
            ),
          ],
        ),
      );
    }

    return SheetScaffold(
      titleText: 'settingsAppIconStyle'.tr(),
      heightFactor: 0.45,
      child: GridView.count(
        crossAxisCount: 2,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 16,
        crossAxisSpacing: 12,
        childAspectRatio: 1.0,
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 8),
        children: [
          Center(
            child: iconTile(
              name: null,
              asset: AppIconService.defaultIconAsset,
              label: 'settingsAppIconDefault'.tr(),
            ),
          ),
          Center(
            child: iconTile(
              name: AppIconService.cuiteIconName,
              asset: AppIconService.cuiteIconAsset,
              label: 'settingsAppIconCuite'.tr(),
            ),
          ),
          Center(
            child: iconTile(
              name: AppIconService.legacyIconName,
              asset: AppIconService.legacyIconAsset,
              label: 'settingsAppIconLegacy'.tr(),
            ),
          ),
        ],
      ),
    );
  }
}
