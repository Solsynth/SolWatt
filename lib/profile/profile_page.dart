import 'package:auto_route/auto_route.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:island_ui_foundation/island_ui_foundation.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:solar_network_foundation/solar_network_foundation.dart'
    as foundation;
import 'package:solar_network_sdk/solar_network_sdk.dart';

import 'package:solwatt/flywheel/flywheel_page.dart';
import 'package:solwatt/main.dart' show gateRouteName;
import 'package:solwatt/network.dart';
import 'package:solwatt/theme.dart';
import 'package:solwatt/ui/account_avatar.dart';
import 'package:solwatt/ui/cloud_files.dart';
import 'package:solwatt/ui/page_scaffold.dart';
import 'package:solwatt/workspaces/workspace_actions.dart';

/// Account & workspaces hub.
///
/// Hosts the signed-in Solar Network account card (with inline sign-out),
/// full workspace management (switching, creating, opening the per-workspace
/// detail console, editing, members, plans/quotas, leaving, and deleting),
/// and the active workspace's Flywheel usage — all styled as borderless,
/// divider-free tonal Islands.
@RoutePage()
class ProfilePage extends ConsumerWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(userInfoProvider);
    final selected = ref.watch(selectedWorkspaceProvider).value;

    Future<void> refresh() async {
      ref.invalidate(solWattProfileProvider);
      ref.invalidate(userInfoProvider);
      ref.invalidate(workspacesProvider);
      if (selected != null) {
        ref.invalidate(flywheelAppsProvider(selected.id));
      }
      try {
        await ref.read(workspacesProvider.future);
      } catch (_) {
        // Error state is rendered inline by the workspaces island.
      }
    }

    Future<void> signOut() async {
      await ref.read(authenticatorProvider).clear();
      await clearSelectedWorkspace(ref.read(secureStorageProvider));
      invalidateSessionScope(ref);
      if (!context.mounted) return;
      context.router.replaceAll([const PageRouteInfo(gateRouteName)]);
    }

    return PageScaffold(
      title: 'profile'.tr(),
      subtitle: 'accountAndWorkspaces'.tr(),
      maxContentWidth: 720,
      // The bottom bar already names the place, so a phone spends no row on
      // a title; the account island leads the page instead.
      showAppBar: isWideScreen(context),
      action: IconButton.filledTonal(
        tooltip: 'refresh'.tr(),
        onPressed: refresh,
        icon: const Icon(Symbols.refresh),
      ),
      child: RefreshIndicator(
        onRefresh: refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.only(
            bottom: MediaQuery.paddingOf(context).bottom + SolSpace.xxl,
          ),
          children: [
            _AccountIsland(profile: profile, onSignOut: signOut),
            const SizedBox(height: SolSpace.xl),
            const _WorkspacesIsland(),
            // Flywheel is account activity, so it lives under Profile instead
            // of taking a destination of its own in the rail.
            const SizedBox(height: SolSpace.xl),
            const FlywheelSection(),
          ],
        ),
      ),
    );
  }
}

/// Top tonal island carrying the signed-in account identity and an inline
/// sign-out button, avoiding a separate full-width sign-out card.
class _AccountIsland extends StatelessWidget {
  const _AccountIsland({required this.profile, required this.onSignOut});

  final AsyncValue<SnAccount?> profile;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final text = theme.textTheme;

    return Material(
      color: scheme.surfaceContainerLow,
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      shadowColor: Colors.transparent,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(SolRadius.card),
      ),
      child: Padding(
        padding: const EdgeInsets.all(SolSpace.xl),
        child: Row(
          children: [
            Expanded(
              child: profile.when(
                loading: () => Row(
                  children: [
                    const SizedBox.square(
                      dimension: 52,
                      child: Center(
                        child: SizedBox.square(
                          dimension: 22,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      ),
                    ),
                    const SizedBox(width: SolSpace.lg),
                    Expanded(
                      child: Text(
                        'loadingProfile'.tr(),
                        style: text.titleMedium,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                error: (_, _) => Row(
                  children: [
                    const IconBadge(icon: Symbols.person, size: 52),
                    const SizedBox(width: SolSpace.lg),
                    Expanded(
                      child: Text(
                        'solarNetworkAccount'.tr(),
                        style: text.titleMedium,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                data: (user) {
                  if (user == null) {
                    return Row(
                      children: [
                        const IconBadge(icon: Symbols.person, size: 52),
                        const SizedBox(width: SolSpace.lg),
                        Expanded(
                          child: Text(
                            'solarNetworkAccount'.tr(),
                            style: text.titleMedium,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    );
                  }
                  return Row(
                    children: [
                      AccountAvatar(
                        displayName: user.solWattDisplayName,
                        avatarUrl: user.solWattAvatarUrl,
                        radius: 26,
                      ),
                      const SizedBox(width: SolSpace.lg),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              user.solWattDisplayName,
                              style: text.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: SolSpace.xxs),
                            Text(
                              '@${user.name}',
                              style: text.bodyMedium?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
            const SizedBox(width: SolSpace.md),
            FilledButton.tonalIcon(
              onPressed: onSignOut,
              icon: const Icon(Symbols.logout, size: 18),
              label: Text('signOutAction'.tr()),
            ),
          ],
        ),
      ),
    );
  }
}

/// Merged workspace management island: lists every workspace the signed-in
/// account can reach, opens the per-workspace console on tap, offers one-tap
/// switching for inactive workspaces, and carries all management actions.
class _WorkspacesIsland extends ConsumerWidget {
  const _WorkspacesIsland();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workspaces = ref.watch(workspacesProvider);
    final selected = ref.watch(selectedWorkspaceProvider).value;

    return IslandSection(
      title: 'yourWorkspaces'.tr(),
      trailing: FilledButton.tonalIcon(
        onPressed: () => createWorkspaceAction(context, ref),
        icon: const Icon(Symbols.add, size: 18),
        label: Text('new'.tr()),
      ),
      child: workspaces.when(
        loading: () => const Padding(
          padding: EdgeInsets.symmetric(vertical: SolSpace.xxl),
          child: Center(child: CircularProgressIndicator()),
        ),
        error: (error, _) => Padding(
          padding: const EdgeInsets.all(SolSpace.xl),
          child: Column(
            children: [
              Icon(
                Symbols.error,
                size: 28,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              const SizedBox(height: SolSpace.sm),
              Text(
                wattApiErrorMessage(error),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: SolSpace.md),
              FilledButton.tonalIcon(
                onPressed: () => ref.invalidate(workspacesProvider),
                icon: const Icon(Symbols.refresh, size: 18),
                label: Text('tryAgain'.tr()),
              ),
            ],
          ),
        ),
        data: (items) {
          if (items.isEmpty) {
            return Padding(
              padding: const EdgeInsets.all(SolSpace.xxl),
              child: Column(
                children: [
                  Icon(
                    Symbols.workspaces,
                    size: 32,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(height: SolSpace.sm),
                  Text(
                    'noWorkspaces'.tr(),
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: SolSpace.xs),
                  Text(
                    'noWorkspacesEmpty'.tr(),
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: SolSpace.lg),
                  FilledButton.tonalIcon(
                    onPressed: () => createWorkspaceAction(context, ref),
                    icon: const Icon(Symbols.add, size: 18),
                    label: Text('createWorkspace'.tr()),
                  ),
                ],
              ),
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final workspace in items)
                _WorkspaceIslandRow(
                  workspace: workspace,
                  isActive: selected?.id == workspace.id,
                ),
            ],
          );
        },
      ),
    );
  }
}

class _WorkspaceIslandRow extends ConsumerWidget {
  const _WorkspaceIslandRow({required this.workspace, required this.isActive});

  final Workspace workspace;
  final bool isActive;

  void _openConsole(BuildContext context) => context.router.pushPath(
    '/workspaces/${Uri.encodeComponent(workspace.slug)}',
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final kindLabel = workspace.isIndividual
        ? 'personalWorkspace'.tr()
        : 'organizationWorkspace'.tr();
    final background = workspace.background;
    final backgroundPreview = background == null
        ? null
        : foundation.cloudFileImageProvider(
            serverUrl: kSolarNetworkApiBase,
            id: background.id,
            storageUrl: background.storageUrl,
            workspaceId: workspace.id,
          );

    return Material(
      color: isActive
          ? scheme.primaryContainer.withValues(alpha: 0.45)
          : Colors.transparent,
      child: InkWell(
        onTap: () => _openConsole(context),
        child: Stack(
          children: [
            if (backgroundPreview != null)
              Positioned.fill(
                child: Image(
                  image: backgroundPreview,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
            if (backgroundPreview != null)
              Positioned.fill(
                child: ColoredBox(
                  color: (isActive
                          ? scheme.primaryContainer
                          : scheme.surfaceContainerLow)
                      .withValues(alpha: 0.84),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                SolSpace.xl,
                SolSpace.md,
                SolSpace.sm,
                SolSpace.md,
              ),
              child: Row(
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      CloudFileAvatar(
                        file: workspace.picture,
                        workspaceId: workspace.id,
                        fallbackIcon: Symbols.workspaces,
                        size: 44,
                        selected: isActive,
                        borderRadius: workspace.isIndividual
                            ? BorderRadius.circular(SolRadius.pill)
                            : null,
                        assumeImage: true,
                      ),
                      if (isActive)
                        Positioned(
                          right: -2,
                          bottom: -2,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: scheme.surfaceContainerLow,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Symbols.check_circle,
                              size: 16,
                              color: scheme.primary,
                              fill: 1,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(width: SolSpace.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          workspace.name,
                          style: text.titleMedium?.copyWith(
                            fontWeight: isActive
                                ? FontWeight.w700
                                : FontWeight.w600,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: SolSpace.xxs),
                        Text(
                          '@${workspace.slug} · $kindLabel · ${workspace.planName}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (!isActive)
                    IconButton(
                      tooltip: 'workspaceSetActive'.tr(),
                      onPressed: () => activateWorkspaceAction(ref, workspace),
                      icon: Icon(
                        Symbols.swap_horiz_rounded,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  PopupMenuButton<String>(
                    tooltip: 'workspaceActions'.tr(),
                    icon: Icon(
                      Symbols.more_vert,
                      color: scheme.onSurfaceVariant,
                    ),
                    onSelected: (value) {
                      switch (value) {
                        case 'open':
                          _openConsole(context);
                        case 'activate':
                          activateWorkspaceAction(ref, workspace);
                        case 'edit':
                          editWorkspaceAction(context, ref, workspace);
                        case 'members':
                          showWorkspaceMembers(context, workspace);
                        case 'plan':
                          showWorkspaceQuota(context, ref, workspace);
                        case 'leave':
                          leaveWorkspaceAction(context, ref);
                        case 'delete':
                          deleteWorkspaceAction(context, ref, workspace);
                      }
                    },
                    itemBuilder: (context) => [
                      PopupMenuItem(
                        value: 'open',
                        child: ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Symbols.open_in_new),
                          title: Text('manage'.tr()),
                        ),
                      ),
                      if (!isActive)
                        PopupMenuItem(
                          value: 'activate',
                          child: ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Symbols.check_circle),
                            title: Text('workspaceSetActive'.tr()),
                          ),
                        ),
                      PopupMenuItem(
                        value: 'edit',
                        child: ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Symbols.edit),
                          title: Text('edit'.tr()),
                        ),
                      ),
                      PopupMenuItem(
                        value: 'members',
                        child: ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Symbols.group),
                          title: Text('manageMembers'.tr()),
                        ),
                      ),
                      PopupMenuItem(
                        value: 'plan',
                        child: ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Symbols.workspace_premium),
                          title: Text('planAndQuotas'.tr()),
                        ),
                      ),
                      if (isActive)
                        PopupMenuItem(
                          value: 'leave',
                          child: ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Symbols.logout),
                            title: Text('leaveWorkspace'.tr()),
                          ),
                        ),
                      PopupMenuItem(
                        value: 'delete',
                        child: ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(Symbols.delete, color: scheme.error),
                          title: Text(
                            'delete'.tr(),
                            style: TextStyle(color: scheme.error),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
