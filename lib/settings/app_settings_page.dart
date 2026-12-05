import 'package:auto_route/auto_route.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:island_ui_foundation/island_ui_foundation.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:solsynth_express/solsynth_express.dart';

import 'package:solwatt/core/config.dart';
import 'package:solwatt/core/services/app_icon_service.dart';
import 'package:solwatt/route.dart';
import 'package:solwatt/shared/widgets/alert.dart';
import 'package:solwatt/theme.dart';
import 'package:solwatt/ui/page_scaffold.dart';

/// Tile padding for settings rows, matching Solian's settings list so the
/// leading icons sit clear of the card edge.
const _kSettingsTilePadding = EdgeInsets.only(left: 24, right: 16);

/// Settings tab host: the settings list is the tab's root and About pushes on
/// top of it, so opening About keeps the shell and comes back to the list.
@RoutePage()
class AppSettingsPage extends StatelessWidget {
  const AppSettingsPage({super.key});

  @override
  Widget build(BuildContext context) => const AutoRouter();
}

/// App-wide preferences: display language, appearance (theme mode and accent
/// color), and the app icon. Mirrors Solian's Appearance settings category;
/// preferences persist in SharedPreferences and the theme/locale apply
/// app-wide, while the icon choice is stored by the iOS/macOS runner.
@RoutePage()
class AppSettingsHomePage extends ConsumerWidget {
  const AppSettingsHomePage({super.key});

  static String languageDisplayName(BuildContext context, Locale locale) {
    // Show each language in its own name so the choice reads identically in
    // both locales.
    return switch ('${locale.languageCode}-${locale.countryCode}') {
      'en-US' => 'English — United States',
      'zh-CN' => '简体中文',
      _ => locale.toString(),
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(appThemeModeProvider);
    final accent = ref.watch(appAccentColorProvider);

    return PageScaffold(
      title: 'settings'.tr(),
      subtitle: 'settingsSubtitle'.tr(),
      // The bottom bar already names the place, so a phone spends no row on
      // a title; the settings list starts at the top.
      showAppBar: isWideScreen(context),
      child: ListView(
        // The phone's floating navigation overlays the page, so the list
        // reserves its clearance to keep the last rows reachable.
        padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
        children: [
          _SettingsSection(
            title: 'settingsLanguageSection'.tr(),
            children: [
              ListTile(
                contentPadding: _kSettingsTilePadding,
                leading: const Icon(Symbols.translate),
                title: Text('settingsDisplayLanguage'.tr()),
                trailing: DropdownButtonHideUnderline(
                  child: DropdownButton<Locale?>(
                    value: context.locale,
                    items: [
                      for (final locale in context.supportedLocales)
                        DropdownMenuItem<Locale?>(
                          value: locale,
                          child: Text(
                            AppSettingsHomePage.languageDisplayName(
                              context,
                              locale,
                            ),
                          ),
                        ),
                      DropdownMenuItem<Locale?>(
                        value: null,
                        child: Text('settingsLanguageSystem'.tr()),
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
              ),
            ],
          ),
          const SizedBox(height: SolSpace.xl),
          _SettingsSection(
            title: 'settingsAppearanceSection'.tr(),
            children: [
              ListTile(
                contentPadding: _kSettingsTilePadding,
                leading: const Icon(Symbols.dark_mode),
                title: Text('settingsThemeMode'.tr()),
                trailing: DropdownButtonHideUnderline(
                  child: DropdownButton<ThemeMode>(
                    value: themeMode,
                    items: [
                      DropdownMenuItem(
                        value: ThemeMode.system,
                        child: Text('settingsThemeModeSystem'.tr()),
                      ),
                      DropdownMenuItem(
                        value: ThemeMode.light,
                        child: Text('settingsThemeModeLight'.tr()),
                      ),
                      DropdownMenuItem(
                        value: ThemeMode.dark,
                        child: Text('settingsThemeModeDark'.tr()),
                      ),
                    ],
                    onChanged: (value) {
                      if (value != null) {
                        ref.read(appThemeModeProvider.notifier).set(value);
                      }
                    },
                  ),
                ),
              ),
              ListTile(
                contentPadding: _kSettingsTilePadding,
                leading: const Icon(Symbols.palette),
                title: Text('settingsAccentColor'.tr()),
                subtitle: Text('settingsAccentColorDescription'.tr()),
              ),
              Padding(
                // Align the swatches with the title text: tile padding (24) +
                // leading column (40) + title gap (16).
                padding: const EdgeInsets.fromLTRB(80, 0, 16, 16),
                child: Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    for (final color in kAccentColorOptions)
                      _AccentDot(
                        color: color,
                        selected: accent == color.toARGB32(),
                        onTap: () => ref
                            .read(appAccentColorProvider.notifier)
                            .set(accent == color.toARGB32() ? null : color),
                      ),
                  ],
                ),
              ),
            ],
          ),
          if (AppIconService.instance.isSupported) ...[
            const SizedBox(height: SolSpace.xl),
            _SettingsSection(
              title: 'settingsAppIconSection'.tr(),
              children: [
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
          ],
          const SizedBox(height: SolSpace.xl),
          const _UpdatesSection(),
          const SizedBox(height: SolSpace.xl),
          _SettingsSection(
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

/// A quiet section label over one tonal island.
///
/// Island UI separates regions by tone: the card is a slightly deeper sheet of
/// the same paper, with no outline and no rules between rows.
class _SettingsSection extends StatelessWidget {
  const _SettingsSection({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: SolSpace.sm),
          child: Text(
            title.toUpperCase(),
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
              letterSpacing: 1.2,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        Material(
          color: scheme.surfaceContainerLow,
          elevation: 0,
          surfaceTintColor: Colors.transparent,
          shadowColor: Colors.transparent,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(SolRadius.card),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ],
    );
  }
}

/// Update checks against the Solsynth Express distribution service, mirroring
/// Solian's block: the launch check's switch, the release channel, the newest
/// published release (opens the release sheet) and cleanup of the artifacts
/// the installer leaves behind in temporary storage.
class _UpdatesSection extends HookConsumerWidget {
  const _UpdatesSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final updateChecksEnabled = ref.watch(updateChecksEnabledProvider);
    final updateChannel = ref.watch(updateChannelProvider);
    final latestReleaseRefreshNonce = useState(0);
    final updateService = UpdateService(
      channel: updateChannel,
      productId: kDistributionProductId,
      enabled: updateChecksEnabled,
    );
    final latestRelease = useFuture(
      useMemoized(() => updateService.fetchLatestRelease(), [
        latestReleaseRefreshNonce.value,
        updateChecksEnabled,
        updateChannel,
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

    return _SettingsSection(
      title: 'settingsUpdatesSection'.tr(),
      children: [
        ListTile(
          contentPadding: _kSettingsTilePadding,
          leading: const Icon(Symbols.update),
          title: Text('settingsCheckForUpdates'.tr()),
          subtitle: Text('settingsCheckForUpdatesHelper'.tr()),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Switch(
                value: updateChecksEnabled,
                onChanged: (value) => ref
                    .read(updateChecksEnabledProvider.notifier)
                    .setEnabled(value),
              ),
              IconButton(
                icon: const Icon(Symbols.refresh),
                tooltip: 'refresh'.tr(),
                onPressed: () => latestReleaseRefreshNonce.value++,
              ),
            ],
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
          trailing: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: updateChannel,
              items: [
                for (final name in channelNames)
                  DropdownMenuItem(
                    value: name,
                    child: Text(channelLabel(name)),
                  ),
              ],
              onChanged: (value) {
                if (value != null) {
                  ref.read(updateChannelProvider.notifier).setChannel(value);
                }
              },
            ),
          ),
        ),
        ListTile(
          contentPadding: _kSettingsTilePadding,
          leading: const Icon(Symbols.cloud_download),
          title: Text('settingsLatestRelease'.tr()),
          subtitle: latestRelease.connectionState == ConnectionState.waiting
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
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(
            color: selected ? scheme.primary : scheme.outlineVariant,
            width: selected ? 3 : 1,
          ),
        ),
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
                borderRadius: BorderRadius.circular(17),
                border: Border.all(
                  color: selected
                      ? theme.colorScheme.primary
                      : theme.colorScheme.outlineVariant,
                  width: selected ? 3 : 1,
                ),
              ),
              padding: const EdgeInsets.all(2),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(13),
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
        ],
      ),
    );
  }
}
