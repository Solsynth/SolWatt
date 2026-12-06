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

/// Tile padding for settings rows, matching Solian's settings list so leading
/// icons sit comfortably clear of the tonal island edge.
const _kSettingsTilePadding = EdgeInsets.symmetric(
  horizontal: SolSpace.xl,
  vertical: SolSpace.xs,
);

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
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  SolSpace.xl,
                  SolSpace.sm,
                  SolSpace.xl,
                  SolSpace.lg,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Icon(
                            Symbols.palette,
                            color: Theme.of(
                              context,
                            ).colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(width: SolSpace.lg),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'settingsAccentColor'.tr(),
                                style: Theme.of(context).textTheme.bodyLarge,
                              ),
                              const SizedBox(height: SolSpace.xxs),
                              Text(
                                'settingsAccentColorDescription'.tr(),
                                style: Theme.of(context).textTheme.bodyMedium
                                    ?.copyWith(
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.onSurfaceVariant,
                                    ),
                              ),
                              const SizedBox(height: SolSpace.md),
                              Wrap(
                                spacing: SolSpace.md,
                                runSpacing: SolSpace.md,
                                children: [
                                  for (final color in kAccentColorOptions)
                                    _AccentDot(
                                      color: color,
                                      selected: accent == color.toARGB32(),
                                      onTap: () => ref
                                          .read(appAccentColorProvider.notifier)
                                          .set(
                                            accent == color.toARGB32()
                                                ? null
                                                : color,
                                          ),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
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
        ],
      ),
    );
  }
}
