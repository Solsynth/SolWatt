import 'package:auto_route/auto_route.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:solwatt/ideask/ideask_page.dart';
import 'package:solwatt/drive/favorites.dart';
import 'package:solwatt/drive/usage.dart';
import 'package:solwatt/drive/widgets/drive_pane_switch.dart';
import 'package:solwatt/drive/widgets/storage_meter.dart';
import 'package:solwatt/network.dart';
import 'package:solwatt/route.dart';
import 'package:solwatt/shared/widgets/pill_surface.dart';
import 'package:solwatt/shell/mobile_create_action.dart';
import 'package:solwatt/theme.dart';
import 'package:solwatt/ui/account_avatar.dart';
import 'package:solwatt/workspace/components/workspace_header.dart';
import 'package:solwatt/workspace/workspace_models.dart';
import 'package:solwatt/workspace/workspace_state.dart';

/// The lens switcher pill a phone's title bar leads with: the active lens'
/// name, with the workspace/favorites/lens sheet behind it.
class MobileLensSwitcher extends ConsumerWidget {
  final WorkspaceLens activeLens;
  final ValueChanged<WorkspaceLens> onSelectLens;

  const MobileLensSwitcher({
    super.key,
    required this.activeLens,
    required this.onSelectLens,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;

    return InkWell(
      key: const ValueKey('lens-switcher'),
      borderRadius: SolRadius.pillRadius,
      onTap: () => _showWorkspaceSwitcherSheet(context, ref),
      child: PillSurface(
        t: 0.85,
        radius: SolRadius.pillRadius,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: SolSpace.md,
          vertical: 6,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(activeLens.icon, size: 16, color: scheme.primary),
            const SizedBox(width: 6),
            // The strip keeps the tabs' room: a longer lens name truncates
            // rather than pushing the open documents off screen.
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 88),
              child: Text(
                activeLens.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(
                  context,
                ).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(width: 4),
            const Icon(Symbols.arrow_drop_down_rounded, size: 18),
          ],
        ),
      ),
    );
  }

  void _showWorkspaceSwitcherSheet(BuildContext context, WidgetRef ref) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => _WorkspaceSwitcherSheet(
        activeLens: activeLens,
        onSelectLens: (lens) {
          Navigator.of(ctx).pop();
          onSelectLens(lens);
        },
      ),
    );
  }
}

class _WorkspaceSwitcherSheet extends ConsumerWidget {
  final WorkspaceLens activeLens;
  final ValueChanged<WorkspaceLens> onSelectLens;

  const _WorkspaceSwitcherSheet({
    required this.activeLens,
    required this.onSelectLens,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final showIdeask = ref.watch(ideaskEntryVisibleProvider);
    final localFavorites = ref.watch(favoritesProvider);
    final driveFavorites =
        ref.watch(driveFavoriteEntitiesProvider).value ?? const [];
    final favorites = [
      ...localFavorites.where((item) => item.domain != WorkspaceDomain.drive),
      ...driveFavorites,
    ].where((item) => showIdeask || !isIdeaskDomain(item.domain)).toList();
    final recent = [
      for (final item in ref.watch(recentEntitiesProvider))
        if (showIdeask || !isIdeaskDomain(item.domain)) item,
    ];
    final workspace = ref.watch(selectedWorkspaceProvider).value;
    final account = ref.watch(userInfoProvider).value;

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      maxChildSize: 0.92,
      minChildSize: 0.45,
      builder: (context, scrollController) => ListView(
        controller: scrollController,
        padding: const EdgeInsets.fromLTRB(
          SolSpace.lg,
          0,
          SolSpace.lg,
          SolSpace.xxl,
        ),
        children: [
          Row(
            children: [
              Text(
                workspace?.name ?? 'workspace'.tr(),
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: () => onSelectLens(WorkspaceLens.profile),
                icon: const Icon(Symbols.swap_horiz_rounded, size: 16),
                label: Text('switch'.tr()),
              ),
            ],
          ),
          if (recent.isNotEmpty) ...[
            const SizedBox(height: SolSpace.md),
            Text(
              'recent'.tr().toUpperCase(),
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: SolSpace.xs),
            for (final item in recent.take(4))
              WorkspaceListRow(
                leading: Icon(item.domain.icon, size: 18),
                title: Text(item.title),
                subtitle: Text(item.domain.label),
                onTap: () {
                  Navigator.of(context).pop();
                  ref.read(peekProvider.notifier).open(item);
                },
              ),
          ],
          const SizedBox(height: SolSpace.md),
          Text(
            'favorites'.tr(),
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: SolSpace.xs),
          if (favorites.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: SolSpace.sm),
              child: Text(
                'noFavoritesHint'.tr(),
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
              ),
            )
          else
            for (final item in favorites)
              WorkspaceListRow(
                leading: Icon(
                  item.domain.icon,
                  size: 18,
                  color: scheme.primary,
                ),
                title: Text(item.title),
                subtitle: Text(item.domain.label),
                onTap: () {
                  Navigator.of(context).pop();
                  ref.read(peekProvider.notifier).open(item);
                },
              ),
          const SizedBox(height: SolSpace.md),
          Text(
            'lenses'.tr().toUpperCase(),
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: SolSpace.xs),
          for (final lens in [
            WorkspaceLens.mail,
            if (showIdeask) WorkspaceLens.todo,
            WorkspaceLens.drive,
          ])
            WorkspaceListRow(
              selected: activeLens == lens,
              leading: Icon(lens.icon, size: 20),
              title: Text(lens.label),
              onTap: () => onSelectLens(lens),
            ),
          if (activeLens == WorkspaceLens.drive) ...[
            const SizedBox(height: SolSpace.md),
            const _DriveSheetControls(),
          ],
          const SizedBox(height: SolSpace.lg),
          for (final lens in [WorkspaceLens.profile, WorkspaceLens.settings])
            WorkspaceListRow(
              selected: activeLens == lens,
              leading: lens == WorkspaceLens.profile
                  ? AccountAvatar(
                      displayName: account?.solWattDisplayName,
                      avatarUrl: account?.solWattAvatarUrl,
                      radius: 10,
                    )
                  : Icon(lens.icon, size: 20),
              title: Text(lens.label),
              onTap: () => onSelectLens(lens),
            ),
        ],
      ),
    );
  }
}

/// Mobile (< 600px) bottom navigation: the lenses the navigation carries as
/// icon-only destinations inside a floating [PillSurface] capsule — Solian's
/// pill bar — flanked by two round floating actions: the drawer on the left,
/// the create action on the right.
///
/// The shell positions the row above the bottom safe area and slides it out of
/// the viewport when the footer pill hides.
class MobileBottomNavBar extends ConsumerWidget {
  /// Vertical space from the bottom safe area to the top edge of the bar
  /// (`SolSpace.md` bottom margin + `56px` bar height).
  static const double bottomClearance = SolSpace.md + 56;

  /// Lenses the bar offers, in order. The shell already filters the ones
  /// navigation must not carry, so the bar renders this list as given.
  final List<WorkspaceLens> lenses;

  /// The lens the canvas currently shows.
  final WorkspaceLens activeLens;

  final ValueChanged<WorkspaceLens> onSelectLens;

  /// Opens the shell's drawer. The leading round action carries it so the
  /// top band never has to.
  final VoidCallback onOpenDrawer;

  const MobileBottomNavBar({
    super.key,
    required this.lenses,
    required this.activeLens,
    required this.onSelectLens,
    required this.onOpenDrawer,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pageAction = ref.watch(
      mobileCreateActionsProvider.select(
        (actions) => actions[activeLens]?.action,
      ),
    );
    return Row(
      children: [
        _CircleBarAction(
          tooltip: MaterialLocalizations.of(context).openAppDrawerTooltip,
          icon: Symbols.menu_rounded,
          onPressed: onOpenDrawer,
        ),
        const SizedBox(width: SolSpace.sm),
        Expanded(
          child: PillSurface(
            t: 1.0,
            radius: SolRadius.pillRadius,
            contentPadding: const EdgeInsets.symmetric(horizontal: SolSpace.xs),
            child: SizedBox(
              height: 56,
              child: Row(
                children: [
                  for (final lens in lenses)
                    Expanded(
                      child: _NavPillDestination(
                        lens: lens,
                        selected: lens == activeLens,
                        onTap: () => onSelectLens(lens),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: SolSpace.sm),
        // A page that owns a create action (Mail compose, Drive uploads,
        // Ideask create) lends it to the button; the root lenses without one
        // keep the quick-create sheet.
        _CircleBarAction(
          tooltip: pageAction?.tooltip ?? 'new'.tr(),
          icon: Symbols.add_rounded,
          primary: true,
          onPressed: pageAction != null
              ? pageAction.onPressed
              : () => _showQuickCreateSheet(context, ref),
        ),
      ],
    );
  }

  void _showQuickCreateSheet(BuildContext context, WidgetRef ref) {
    final showIdeask = ref.read(ideaskEntryVisibleProvider);
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (showIdeask)
              ListTile(
                leading: const Icon(Symbols.add_rounded),
                title: Text('newFolderPageCollection'.tr()),
                onTap: () {
                  Navigator.of(ctx).pop();
                  onSelectLens(WorkspaceLens.todo);
                  showIdeaskCreateSheet(context, ref);
                },
              ),
            ListTile(
              leading: const Icon(Symbols.mail_rounded),
              title: Text('composeEmail'.tr()),
              onTap: () {
                Navigator.of(ctx).pop();
                onSelectLens(WorkspaceLens.mail);
                context.router.push(MailComposeRoute());
              },
            ),
            if (showIdeask)
              ListTile(
                leading: const Icon(Symbols.check_box_rounded),
                title: Text('openTodo'.tr()),
                onTap: () {
                  Navigator.of(ctx).pop();
                  onSelectLens(WorkspaceLens.todo);
                },
              ),
            ListTile(
              leading: const Icon(Symbols.cloud_upload_rounded),
              title: Text('openDrive'.tr()),
              onTap: () {
                Navigator.of(ctx).pop();
                onSelectLens(WorkspaceLens.drive);
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// One lens inside the navigation capsule. The selected lens paints a
/// full-height stadium that fills almost the whole slot, so the selection
/// reads as a pill of its own rather than a small dot behind the icon.
class _NavPillDestination extends StatelessWidget {
  final WorkspaceLens lens;
  final bool selected;
  final VoidCallback onTap;

  const _NavPillDestination({
    required this.lens,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Semantics(
      button: true,
      selected: selected,
      label: lens.label,
      child: Tooltip(
        message: lens.label,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 3),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            decoration: BoxDecoration(
              color: selected ? scheme.secondaryContainer : Colors.transparent,
              borderRadius: SolRadius.pillRadius,
            ),
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                borderRadius: SolRadius.pillRadius,
                onTap: onTap,
                child: Center(
                  child: Icon(
                    lens.icon,
                    size: 22,
                    fill: selected ? 1 : 0,
                    color: selected
                        ? scheme.onSecondaryContainer
                        : scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A round floating action beside the navigation pill: the drawer on the
/// left, the create action on the right. It is a full circle at the pill's
/// own height, so the three pieces read as one floating row.
class _CircleBarAction extends StatelessWidget {
  final IconData icon;
  final String tooltip;

  /// Null paints the action disabled, for a page whose create action is
  /// temporarily unavailable (for example while a list is multi-selecting).
  final VoidCallback? onPressed;

  /// The create action is the row's primary; the drawer stays tonal.
  final bool primary;

  const _CircleBarAction({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.primary = false,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final foreground = primary ? scheme.onPrimary : scheme.onSurfaceVariant;

    return Tooltip(
      message: tooltip,
      child: SizedBox.square(
        dimension: 56,
        child: Material(
          color: primary ? scheme.primary : scheme.surfaceContainer,
          elevation: 2,
          shadowColor: scheme.shadow.withValues(alpha: 0.18),
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            child: Icon(
              icon,
              size: 24,
              color: onPressed == null
                  ? foreground.withValues(alpha: 0.38)
                  : foreground,
            ),
          ),
        ),
      ),
    );
  }
}

/// The drive controls the desktop sidebar carries, for the phone switcher
/// sheet: the pane switch and the storage meter. The drawer closes after a
/// pane choice so the browser underneath is what the reader sees.
class _DriveSheetControls extends ConsumerWidget {
  const _DriveSheetControls();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(driveBrowseModeProvider);
    final storage = ref.watch(driveStorageUsageProvider).value;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DrivePaneSwitch(
          mode: mode,
          onSelect: (mode) {
            ref.read(driveBrowseModeProvider.notifier).select(mode);
            Navigator.of(context).pop();
          },
        ),
        if (storage != null) ...[
          const SizedBox(height: SolSpace.md),
          InkWell(
            borderRadius: BorderRadius.circular(SolRadius.xs),
            onTap: () => showDriveUsageSheet(context, storage),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: SolSpace.xs,
                vertical: SolSpace.xs,
              ),
              child: DriveStorageMeter(storage: storage),
            ),
          ),
        ],
      ],
    );
  }
}
