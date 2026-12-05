import 'package:auto_route/auto_route.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:solwatt/theme.dart';
import 'package:solwatt/ui/page_scaffold.dart';

/// About page: app identity, legal links, and developer credits. Mirrors
/// Solian's About screen, trimmed to the app-wide facts SolWatt owns.
@RoutePage()
class AboutPage extends ConsumerWidget {
  const AboutPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PageScaffold(
      title: 'about'.tr(),
      subtitle: 'aboutSubtitle'.tr(),
      child: FutureBuilder<PackageInfo>(
        future: PackageInfo.fromPlatform(),
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(
              child: SizedBox.square(
                dimension: 24,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            );
          }
          if (snapshot.hasError || snapshot.data == null) {
            return Center(child: Text('aboutLoadFailed'.tr()));
          }
          final info = snapshot.data!;
          return ListView(
            // Keep the last rows clear of the floating navigation and the
            // home indicator; an explicit padding opts out of MediaQuery's.
            padding: EdgeInsets.only(
              bottom: MediaQuery.paddingOf(context).bottom,
            ),
            children: [
              _AboutHeader(info: info),
              const SizedBox(height: SolSpace.xl),
              _AboutSection(
                title: 'aboutAppSection'.tr(),
                children: [
                  _AboutInfoRow(
                    icon: Symbols.info,
                    label: 'aboutAppName'.tr(),
                    value: info.appName,
                  ),
                  _AboutInfoRow(
                    icon: Symbols.tag,
                    label: 'aboutVersion'.tr(),
                    value: info.version,
                  ),
                  _AboutInfoRow(
                    icon: Symbols.build,
                    label: 'aboutBuildNumber'.tr(),
                    value: info.buildNumber,
                  ),
                  _AboutInfoRow(
                    icon: Symbols.inventory_2,
                    label: 'aboutPackageName'.tr(),
                    value: info.packageName,
                    copyable: true,
                  ),
                ],
              ),
              const SizedBox(height: SolSpace.xl),
              _AboutSection(
                title: 'aboutLinksSection'.tr(),
                children: [
                  _AboutLinkTile(
                    icon: Symbols.privacy_tip,
                    title: 'aboutPrivacyPolicy'.tr(),
                    onTap: () =>
                        _launch('https://solsynth.dev/terms/privacy-policy'),
                  ),
                  _AboutLinkTile(
                    icon: Symbols.description,
                    title: 'aboutTermsOfService'.tr(),
                    onTap: () =>
                        _launch('https://solsynth.dev/terms/user-agreement'),
                  ),
                  _AboutLinkTile(
                    icon: Symbols.code,
                    title: 'aboutLicenses'.tr(),
                    onTap: () => showLicensePage(
                      context: context,
                      applicationName: info.appName,
                      applicationVersion: 'Version ${info.version}',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: SolSpace.xl),
              _AboutSection(
                title: 'aboutDeveloperSection'.tr(),
                children: [
                  _AboutLinkTile(
                    icon: Symbols.mail,
                    title: 'aboutContact'.tr(),
                    subtitle: 'lily@solsynth.dev',
                    onTap: () => _launch('mailto:lily@solsynth.dev'),
                  ),
                  _AboutLinkTile(
                    icon: Symbols.copyright,
                    title: 'aboutLicense'.tr(),
                    subtitle: 'aboutLicenseContent'.tr(),
                    onTap: () => _launch(
                      'https://github.com/Solsynth/Solian/blob/v3/LICENSE.txt',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: SolSpace.xl),
              Text(
                'aboutCopyright'.tr(
                  namedArgs: {'year': '${DateTime.now().year}'},
                ),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _launch(String url) async {
    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }
}

/// App identity hero: the mark, the name, and the build line, set straight on
/// the page — no frame around the identity itself.
class _AboutHeader extends StatelessWidget {
  const _AboutHeader({required this.info});

  final PackageInfo info;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: SolSpace.sm),
      child: Row(
        children: [
          Container(
            width: 64,
            height: 64,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(SolRadius.md),
            ),
            child: Image.asset('assets/icons/icon.png'),
          ),
          const SizedBox(width: SolSpace.lg),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  info.appName,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: SolSpace.xxs),
                Text(
                  'aboutVersionInfo'.tr(
                    namedArgs: {
                      'version': info.version,
                      'build': info.buildNumber,
                    },
                  ),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A quiet section label over one tonal island: regions separate by tone,
/// never by an outline or a rule between rows.
class _AboutSection extends StatelessWidget {
  const _AboutSection({required this.title, required this.children});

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

/// Label/value row with an optional copy button.
class _AboutInfoRow extends StatelessWidget {
  const _AboutInfoRow({
    required this.icon,
    required this.label,
    required this.value,
    this.copyable = false,
  });

  final IconData icon;
  final String label;
  final String value;
  final bool copyable;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          Icon(icon, size: 18, color: scheme.onSurfaceVariant),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 2),
                SelectableText(value, style: theme.textTheme.bodyMedium),
              ],
            ),
          ),
          if (copyable)
            IconButton(
              icon: const Icon(Symbols.content_copy, size: 16),
              onPressed: () {
                Clipboard.setData(ClipboardData(text: value));
                ScaffoldMessenger.of(
                  context,
                ).showSnackBar(SnackBar(content: Text('copied'.tr())));
              },
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
              tooltip: 'copyToClipboard'.tr(),
            ),
        ],
      ),
    );
  }
}

/// Tappable link row with a chevron.
class _AboutLinkTile extends StatelessWidget {
  const _AboutLinkTile({
    required this.icon,
    required this.title,
    this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final multipleLines = subtitle?.contains('\n') ?? false;
    return Column(
      children: [
        ListTile(
          leading: Padding(
            padding: EdgeInsets.only(top: multipleLines ? 8 : 0),
            child: Icon(icon, size: 20),
          ),
          title: Text(title),
          subtitle: subtitle != null ? Text(subtitle!) : null,
          isThreeLine: multipleLines,
          trailing: Padding(
            padding: EdgeInsets.only(top: multipleLines ? 8 : 0),
            child: const Icon(Symbols.chevron_right),
          ),
          contentPadding: const EdgeInsets.symmetric(horizontal: 16),
          minLeadingWidth: 24,
          onTap: onTap,
        ),
      ],
    );
  }
}
