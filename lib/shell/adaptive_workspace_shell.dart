import 'dart:math' as math;

import 'package:auto_route/auto_route.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:solwatt/ideask/ideask_page.dart';
import 'package:solwatt/ideask/ideask_providers.dart';
import 'package:solwatt/network.dart';
import 'package:solwatt/shell/contextual_sidebar.dart';
import 'package:solwatt/shell/mobile_workspace_chrome.dart';
import 'package:solwatt/shell/workspace_title_bar.dart';
import 'package:solwatt/shell/workspace_tabs.dart';
import 'package:solwatt/shared/widgets/text_editing_focus.dart';
import 'package:solwatt/theme.dart';
import 'package:solwatt/ui/account_avatar.dart';
import 'package:solwatt/ui/cloud_files.dart';
import 'package:solwatt/ui/page_scaffold.dart';
import 'package:solwatt/workspace/omnibox/federated_omnibox.dart';
import 'package:solwatt/workspace/peek/peek_surface.dart';
import 'package:solwatt/workspace/workspace_models.dart';
import 'package:solwatt/workspace/workspace_state.dart';

/// Ordered list of lenses matching [AppShellPage]'s `AutoTabsRouter.routes`.
const List<WorkspaceLens> kShellLenses = [
  WorkspaceLens.mail,
  WorkspaceLens.todo,
  WorkspaceLens.drive,
  WorkspaceLens.profile,
  WorkspaceLens.settings,
];

enum _ViewportClass { desktop, tablet, mobile }

_ViewportClass _classifyViewport(double width) {
  if (width > SolWorkspaceGeometry.desktopBreakpoint) {
    return _ViewportClass.desktop;
  }
  if (width >= SolWorkspaceGeometry.tabletBreakpoint) {
    return _ViewportClass.tablet;
  }
  return _ViewportClass.mobile;
}

/// Lenses whose contextual tree only mirrors the rail's own destinations.
/// Their sidebar would repeat the lens switcher one column over, so the shell
/// leaves that column to the canvas instead.
bool _lensOwnsSidebar(WorkspaceLens lens) => switch (lens) {
  WorkspaceLens.mail || WorkspaceLens.todo || WorkspaceLens.drive => true,
  WorkspaceLens.profile || WorkspaceLens.settings => false,
};

/// Root Adaptive Spatial Shell adapting across Desktop (>1024px 4-zone split),
/// Tablet (600-1024px 2-zone split + docked right sheet), and Mobile (<600px
/// single canvas + top switcher + floating bottom PillSurface omnibox/create
/// + layered DraggableScrollableSheet peek).
class AdaptiveWorkspaceShell extends ConsumerStatefulWidget {
  final bool isShown;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final Widget child;

  const AdaptiveWorkspaceShell({
    super.key,
    required this.isShown,
    required this.selectedIndex,
    required this.onSelected,
    required this.child,
  });

  @override
  ConsumerState<AdaptiveWorkspaceShell> createState() =>
      _AdaptiveWorkspaceShellState();
}

class _AdaptiveWorkspaceShellState
    extends ConsumerState<AdaptiveWorkspaceShell> {
  WorkspaceLens get _activeLens =>
      kShellLenses[widget.selectedIndex.clamp(0, kShellLenses.length - 1)];

  /// The stack router of the active lens, watched so a push inside the lens — a
  /// mail conversation, a task list, a settings child — rebuilds the shell.
  /// The tabs router only notifies on tab switches, not on nested pushes, and
  /// the footer omnibox has to know whether the canvas is still the lens' root.
  StackRouter? _activeLensRouter;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Nullable because the shell is mounted on its own in widget tests, with
    // no tabs router above it.
    final tabs = TabsRouterScope.of(context, watch: true)?.controller;
    final name = tabs?.currentChild?.name;
    final router = name == null ? null : tabs!.innerRouterOf<StackRouter>(name);
    if (router == _activeLensRouter) return;
    _activeLensRouter?.removeListener(_onLensRouteChanged);
    _activeLensRouter?.pagelessRoutesObserver.removeListener(
      _onLensRouteChanged,
    );
    _activeLensRouter = router;
    _activeLensRouter?.addListener(_onLensRouteChanged);
    _activeLensRouter?.pagelessRoutesObserver.addListener(_onLensRouteChanged);
  }

  @override
  void dispose() {
    _activeLensRouter?.removeListener(_onLensRouteChanged);
    _activeLensRouter?.pagelessRoutesObserver.removeListener(
      _onLensRouteChanged,
    );
    super.dispose();
  }

  void _onLensRouteChanged() {
    if (mounted) setState(() {});
  }

  /// Sends the reader to [lens]. The rail addresses a place, not a document,
  /// so arriving at a lens costs no tab: the lens comes back on its root pane
  /// and documents opened elsewhere keep the tabs they own.
  void _selectLens(WorkspaceLens lens) {
    // The drive reads a file in its own pane, not in the lens stack: leaving
    // the lens ends that reading so the browser is what the reader comes back
    // to.
    if (lens != WorkspaceLens.drive) _closeDriveDocuments();
    ref.read(workspaceTabsProvider.notifier).deactivate();
    _gotoLens(lens);
    _nestedStack(lens)?.popUntilRoot();
  }

  void _closeDriveDocuments() {
    final driveTabs = ref
        .read(workspaceTabsProvider)
        .tabs
        .where((tab) => tab.lens == WorkspaceLens.drive);
    for (final tab in driveTabs) {
      ref.read(drivePendingCloseProvider.notifier).request(tab.entityId!);
    }
  }

  /// Switches the lens the canvas shows without touching the bar. Selecting a
  /// tab already decided what is on screen; this only follows it there.
  void _gotoLens(WorkspaceLens lens) {
    final idx = kShellLenses.indexOf(lens);
    if (idx >= 0) widget.onSelected(idx);
  }

  /// Opens [entity] in its domain's lens, so the title bar and the lens agree
  /// on what is on screen. The drive reads files in its own pane, so it takes
  /// a focus request; everything else is routed in the lens' nested stack.
  void _openEntityTab(WorkspaceEntityRef entity) {
    final lens = lensOfDomain(entity.domain);
    _selectLens(lens);
    switch (entity.domain) {
      case WorkspaceDomain.mail:
        // The mail lens owns the conversation routes, so it is asked to bring
        // the conversation forward rather than routed from outside: only it
        // knows which message is the newest one to open.
        ref
            .read(mailPendingFocusProvider.notifier)
            .request(entity.id, fullScreen: true);
      case WorkspaceDomain.todo:
        // Folders and collections are places in the tree: the browser opens
        // them in place rather than pushing a document above itself.
        final selection = ideaskSelectionOf(entity);
        if (selection != null) {
          ref.read(ideaskSelectionProvider.notifier).select(selection);
        }
      case WorkspaceDomain.pages:
        // A page is a document of the strip: claiming its tab is what opens
        // it, and the Todo lens shows the active page in place of the browser.
        ref
            .read(workspaceTabsProvider.notifier)
            .claim(
              domain: WorkspaceDomain.pages,
              entityId: entity.id,
              title: entity.title,
            );
      case WorkspaceDomain.drive:
        ref.read(drivePendingFocusProvider.notifier).request(entity.id);
    }
  }

  /// Brings a tab forward: the lens it belongs to, then the document itself.
  void _selectTab(WorkspaceTab tab) {
    _gotoLens(tab.lens);
    ref.read(workspaceTabsProvider.notifier).activate(tab.key);
    switch (tab.domain) {
      case WorkspaceDomain.mail:
        // The bar knows which message this conversation was showing, so
        // selecting the tab reopens exactly that message in the lens stack.
        final route = routeForTab(tab);
        if (route != null) _nestedStack(tab.lens)?.navigate(route);
      case WorkspaceDomain.todo:
        // A TODO entity the strip could carry (a folder, a collection) is a
        // place the browser shows in place; it has no route to reopen.
        break;
      case WorkspaceDomain.pages:
        // A page is a pane of the lens: activating the tab is what shows it.
        break;
      case WorkspaceDomain.drive:
        ref.read(drivePendingFocusProvider.notifier).request(tab.entityId!);
    }
  }

  /// Closes a document tab.
  ///
  /// The drive owns a reading pane and the page is a pane of the Todo lens, so
  /// those close by dropping the claim; a tab that lives on its lens' nested
  /// stack pops back to the root the reader opened it from.
  void _closeTab(WorkspaceTab tab) {
    switch (tab.domain) {
      case WorkspaceDomain.drive:
        ref.read(drivePendingCloseProvider.notifier).request(tab.entityId!);
      case WorkspaceDomain.mail:
        _nestedStack(tab.lens)?.popUntilRoot();
      case WorkspaceDomain.todo:
      case WorkspaceDomain.pages:
        // A page is a pane of the lens: the strip's active tab is what mounts
        // it, so closing the tab is the whole close.
        break;
    }
    // The strip closes in the same rebuild as the pane, so the bar never names
    // a document that is already gone.
    ref.read(workspaceTabsProvider.notifier).close(tab.key);
  }

  StackRouter? _nestedStack(WorkspaceLens lens) => lensStackRouter(lens);

  void _switchToEntity(WorkspaceEntityRef entity) {
    switch (entity.domain) {
      case WorkspaceDomain.mail:
        _selectLens(WorkspaceLens.mail);
      case WorkspaceDomain.todo:
        _selectLens(WorkspaceLens.todo);
        final selection = ideaskSelectionOf(entity);
        if (selection != null) {
          ref.read(ideaskSelectionProvider.notifier).select(selection);
        }
      case WorkspaceDomain.pages:
        _selectLens(WorkspaceLens.todo);
        ref
            .read(workspaceTabsProvider.notifier)
            .claim(
              domain: WorkspaceDomain.pages,
              entityId: entity.id,
              title: entity.title,
            );
      case WorkspaceDomain.drive:
        _selectLens(WorkspaceLens.drive);
    }
  }

  void _openOmnibox() {
    showFederatedOmnibox(context, onSwitchLens: _switchToEntity);
  }

  /// The one create action: a folder, a page, a collection or a task. Which
  /// one is the reader's choice, not the lens' — the tree holds all four.
  Future<void> _openCreateSheet() async {
    if (!ref.read(ideaskEntryVisibleProvider)) return;
    _selectLens(WorkspaceLens.todo);
    _nestedStack(WorkspaceLens.todo)?.popUntilRoot();
    await showIdeaskCreateSheet(context, ref);
  }

  Future<void> _handleConvertMailToTask(WorkspaceEntityRef mailEntity) async {
    if (!ref.read(ideaskEntryVisibleProvider)) return;
    HapticFeedback.selectionClick();
    // Tasks live in the workspace or in one of its folders. A mail sweep
    // files into the unfiled task list, which always exists.
    if (ref.read(ideaskWorkspaceIdProvider) == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('selectWorkspaceToConvertMail'.tr())),
        );
      }
      return;
    }

    try {
      final createdTask = await ref
          .read(ideaskActionsProvider)
          .createTask(
            task: WorkTaskDraft(
              name: 'followUpTaskName'.tr(
                namedArgs: {'title': mailEntity.title},
              ),
              description: mailEntity.subtitle,
            ),
          );
      final taskEntity = ideaskEntityRefForTask(
        createdTask,
        fallbackTitle: 'unfiledTasks'.tr(),
      );
      ref.read(backlinksProvider.notifier).link(mailEntity, taskEntity);
      ref.read(peekProvider.notifier).open(taskEntity);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'taskCreatedNamed'.tr(namedArgs: {'name': createdTask.name}),
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('taskCreateFailed'.tr(namedArgs: {'error': '$e'})),
          ),
        );
      }
    }
  }

  void _handleSpaceKey() {
    final focused = ref.read(focusedEntityProvider);
    if (focused != null) {
      ref.read(peekProvider.notifier).toggle(focused);
    } else if (ref.read(peekProvider).isOpen) {
      ref.read(peekProvider.notifier).close();
    }
  }

  void _handleEscapeKey() {
    if (ref.read(peekProvider).isOpen) {
      ref.read(peekProvider.notifier).close();
      return;
    }
    ref.read(focusedEntityProvider.notifier).clear();
  }

  void _handleCompleteOrArchiveKey() {
    final target =
        ref.read(focusedEntityProvider) ?? ref.read(peekProvider).current;
    if (target == null || target.domain != WorkspaceDomain.todo) return;
    final updated = target.copyWith(
      isCompleted: !target.isCompleted,
      status: !target.isCompleted ? 'Completed' : 'Open',
    );
    ref.read(peekProvider.notifier).updateCurrentEntity(updated);
  }

  void _handleConvertFocusedMailKey() {
    final target =
        ref.read(focusedEntityProvider) ?? ref.read(peekProvider).current;
    if (target != null && target.domain == WorkspaceDomain.mail) {
      _handleConvertMailToTask(target);
    }
  }

  /// Handles the shell's bare-key grammar — Space, E and T.
  ///
  /// These keys are also ordinary typing, so they are acted on only when the
  /// focused widget is not taking text: a key handler above an editor halts
  /// the event before the editor can insert the character. Modifier chords and
  /// Escape stay global in the [CallbackShortcuts] above this handler.
  KeyEventResult _handleBareKeys(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    if (isTextEditingFocused()) return KeyEventResult.ignored;

    // Match the chords-only grammar the bindings used to enforce: a modifier
    // makes the keystroke something else (⌘E, ⇧Space, …), not an entity verb.
    final keyboard = HardwareKeyboard.instance;
    if (keyboard.isMetaPressed ||
        keyboard.isControlPressed ||
        keyboard.isAltPressed ||
        keyboard.isShiftPressed) {
      return KeyEventResult.ignored;
    }

    final target =
        ref.read(focusedEntityProvider) ?? ref.read(peekProvider).current;
    switch (event.logicalKey) {
      case LogicalKeyboardKey.space:
        if (target == null && !ref.read(peekProvider).isOpen) {
          return KeyEventResult.ignored;
        }
        _handleSpaceKey();
        return KeyEventResult.handled;
      case LogicalKeyboardKey.keyE:
        if (target == null || target.domain != WorkspaceDomain.todo) {
          return KeyEventResult.ignored;
        }
        _handleCompleteOrArchiveKey();
        return KeyEventResult.handled;
      case LogicalKeyboardKey.keyT:
        if (target == null || target.domain != WorkspaceDomain.mail) {
          return KeyEventResult.ignored;
        }
        _handleConvertFocusedMailKey();
        return KeyEventResult.handled;
      default:
        return KeyEventResult.ignored;
    }
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final viewport = _classifyViewport(width);
    final scheme = Theme.of(context).colorScheme;
    final isMac = defaultTargetPlatform == TargetPlatform.macOS;
    final sidebarCollapsed = ref.watch(sidebarCollapsedProvider);
    final tabs = ref.watch(workspaceTabsProvider);
    // A document on screen is a full screen: the lens' list and its sidebar
    // step aside so the document gets the whole canvas.
    final showSidebar =
        !sidebarCollapsed &&
        _lensOwnsSidebar(_activeLens) &&
        !tabs.showsDocument;
    // The floating omnibox belongs to the lens' root pane. A nested page — a
    // mail conversation, a task list, a settings child — leads with Back and
    // owns the screen, as does a document that claimed a tab in this lens, so
    // the pill steps aside and the canvas gets the bottom inset back.
    final nestedPage =
        TabsRouterScope.of(context)?.controller.activeRouterCanPop() ?? false;
    final showsLensDocument = tabs.activeTab?.lens == _activeLens;
    final showFooterPill = !nestedPage && !showsLensDocument;
    // Solian's rule for narrow layouts: navigation belongs to a tab's root.
    // A nested page leads with Back and owns the screen, so the drawer's edge
    // swipe and its entry points are disabled there. A document that claimed
    // a tab is a full screen of the same kind.
    final drawerEnabled = !nestedPage && !showsLensDocument;
    // The phone's bottom bar carries the same lenses the rail does: Ideask's
    // rework hides the Todo lens there too.
    final ideaskVisible = ref.watch(ideaskEntryVisibleProvider);
    final navLenses = [
      for (final lens in kShellLenses)
        if (isLensVisibleInNavigation(lens, ideaskVisible: ideaskVisible)) lens,
    ];

    return CallbackShortcuts(
      bindings: {
        SingleActivator(LogicalKeyboardKey.keyK, meta: isMac, control: !isMac):
            _openOmnibox,
        const SingleActivator(LogicalKeyboardKey.escape): _handleEscapeKey,
      },
      child: Focus(
        autofocus: true,
        // The bare-key grammar sits below the chords: it must be able to
        // ignore Space/E/T while a text input owns the keystroke.
        onKeyEvent: _handleBareKeys,
        child: Scaffold(
          key: widget.isShown ? shellScaffoldKey : null,
          backgroundColor: viewport == _ViewportClass.mobile
              ? scheme.surface
              : scheme.surfaceContainerLowest,
          // The drawer is a root-page surface: a nested page leads with Back,
          // and a document owns the whole canvas, so neither may slide
          // navigation over itself.
          drawerEnableOpenDragGesture: drawerEnabled,
          drawer: switch (viewport) {
            _ViewportClass.desktop => null,
            _ViewportClass.tablet =>
              drawerEnabled
                  ? Drawer(
                      width: SolWorkspaceGeometry.sidebarWidth,
                      child: ContextualSidebar(
                        activeLens: _activeLens,
                        onSelectLens: _selectLens,
                        onOpenEntity: _openEntityTab,
                        onCloseDrawer: () => Navigator.of(context).pop(),
                      ),
                    )
                  : null,
            // A phone reaches the same sidebar through the bottom bar's
            // leading action. Search rides at the top of the drawer because
            // the top strip only stays up while a document is open.
            _ViewportClass.mobile =>
              drawerEnabled
                  ? Drawer(
                      width: SolWorkspaceGeometry.sidebarWidth,
                      child: SafeArea(
                        bottom: false,
                        child: Column(
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(
                                SolSpace.sm,
                                SolSpace.sm,
                                SolSpace.sm,
                                SolSpace.xs,
                              ),
                              child: Material(
                                color: scheme.surfaceContainer,
                                elevation: 0,
                                surfaceTintColor: Colors.transparent,
                                shadowColor: Colors.transparent,
                                clipBehavior: Clip.antiAlias,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(
                                    SolRadius.md,
                                  ),
                                ),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(
                                    SolRadius.md,
                                  ),
                                  onTap: () {
                                    Navigator.of(context).pop();
                                    _openOmnibox();
                                  },
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: SolSpace.md,
                                      vertical: SolSpace.md,
                                    ),
                                    child: Row(
                                      children: [
                                        Icon(
                                          Symbols.search_rounded,
                                          size: 18,
                                          color: scheme.onSurfaceVariant,
                                        ),
                                        const SizedBox(width: SolSpace.sm),
                                        Expanded(
                                          child: Text(
                                            'searchPlaceholder'.tr(),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodyMedium
                                                ?.copyWith(
                                                  color:
                                                      scheme.onSurfaceVariant,
                                                ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            Expanded(
                              child: ContextualSidebar(
                                activeLens: _activeLens,
                                onSelectLens: _selectLens,
                                onOpenEntity: _openEntityTab,
                                onCloseDrawer: () =>
                                    Navigator.of(context).pop(),
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  : null,
          },
          body: switch (viewport) {
            // The rail runs the full height of the body, flush to its top edge
            // and bottom edge: it is the workspace's spine, and the strip
            // starts beside it rather than running across its head.
            _ViewportClass.desktop || _ViewportClass.tablet => Row(
              children: [
                _SlimLensRail(
                  activeLens: _activeLens,
                  sidebarCollapsed: sidebarCollapsed,
                  // A lens with no sidebar has nothing for this button to
                  // toggle, and a nested page or document has no drawer to
                  // open on a tablet.
                  showSidebarToggle: viewport == _ViewportClass.tablet
                      ? drawerEnabled
                      : _lensOwnsSidebar(_activeLens),
                  onSelectLens: _selectLens,
                  onToggleSidebar: viewport == _ViewportClass.tablet
                      ? () => shellScaffoldKey.currentState?.openDrawer()
                      : () => ref
                            .read(sidebarCollapsedProvider.notifier)
                            .toggle(),
                  onOpenOmnibox: _openOmnibox,
                  onMailDroppedToTodo: _handleConvertMailToTask,
                  onOpenCreate: _openCreateSheet,
                ),
                Expanded(
                  child: Column(
                    children: [
                      // The strip is about the documents open in the
                      // workspace; it collapses to nothing while none are.
                      WorkspaceTitleBar(
                        tabs: tabs,
                        onSelect: _selectTab,
                        onClose: _closeTab,
                        onSelectHome: () => _selectLens(_activeLens),
                        onOpenOmnibox: _openOmnibox,
                      ),
                      Expanded(
                        child: viewport == _ViewportClass.desktop
                            ? _DesktopWorkspace(
                                activeLens: _activeLens,
                                showSidebar: showSidebar,
                                onSelectLens: _selectLens,
                                onOpenEntity: _openEntityTab,
                                onOpenFullView: _switchToEntity,
                                canvas: widget.child,
                              )
                            : Stack(
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.only(
                                      right: SolSpace.sm,
                                      bottom: SolSpace.sm,
                                    ),
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(
                                        SolRadius.md,
                                      ),
                                      // The strip above always owns the
                                      // status-bar inset on a tablet, so the
                                      // page must not pay for it again.
                                      child: MediaQuery(
                                        data: MediaQuery.of(context).copyWith(
                                          padding: MediaQuery.paddingOf(
                                            context,
                                          ).copyWith(top: 0),
                                        ),
                                        child: widget.child,
                                      ),
                                    ),
                                  ),
                                  TabletPeekSheet(
                                    onOpenFullView: _switchToEntity,
                                  ),
                                ],
                              ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            _ViewportClass.mobile => TweenAnimationBuilder<double>(
              // No `begin`: the bar starts at its target on first build and
              // only animates when the footer pill's visibility changes.
              tween: Tween<double>(end: showFooterPill ? 1.0 : 0.0),
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeInOutCubic,
              builder: (context, footerVisibility, _) {
                final mq = MediaQuery.of(context);
                // With documents open the strip above owns the status-bar
                // inset, so the canvas is stripped of it: a lens' app bar or
                // SafeArea must not pay for the inset a second time. With the
                // strip collapsed the inset stays with the page, so its app
                // bar paints the notch band in its own colour. The nav bar's
                // clearance is only reserved while the bar is on screen: a
                // nested page owns the bottom inset, so its content may sit
                // at the edge. Animate the reserve with the slide so the page
                // insets never step while the bar leaves or returns.
                final bottomViewReserve =
                    mq.viewPadding.bottom +
                    MobileBottomNavBar.bottomClearance * footerVisibility;
                final bottomPaddingReserve = math.max(
                  mq.padding.bottom,
                  bottomViewReserve - mq.viewInsets.bottom,
                );
                // Slides the bar's top edge just past the screen bottom:
                // Solian's tab shell collapses the same full slot height.
                final footerSlideDistance =
                    MobileBottomNavBar.bottomClearance + mq.viewPadding.bottom;

                return Stack(
                  children: [
                    Column(
                      children: [
                        // The strip belongs to the documents alone: lens
                        // switching lives in the bottom bar, so nothing keeps
                        // the strip up while no document is open.
                        WorkspaceTitleBar(
                          tabs: tabs,
                          onSelect: _selectTab,
                          onClose: _closeTab,
                          onSelectHome: () => _selectLens(_activeLens),
                          onOpenOmnibox: _openOmnibox,
                          compact: true,
                        ),
                        Expanded(
                          child: MediaQuery(
                            data: mq.copyWith(
                              padding: mq.padding.copyWith(
                                top: tabs.tabs.isEmpty ? mq.padding.top : 0,
                                bottom: bottomPaddingReserve,
                              ),
                              viewPadding: mq.viewPadding.copyWith(
                                bottom: bottomViewReserve,
                              ),
                            ),
                            child: widget.child,
                          ),
                        ),
                      ],
                    ),
                    if (showFooterPill || footerVisibility > 0)
                      Positioned(
                        left: SolSpace.lg,
                        right: SolSpace.lg,
                        bottom: mq.viewPadding.bottom + SolSpace.md,
                        child: IgnorePointer(
                          ignoring: !showFooterPill,
                          child: ExcludeSemantics(
                            excluding: !showFooterPill,
                            child: Transform.translate(
                              offset: Offset(
                                0,
                                (1 - footerVisibility) * footerSlideDistance,
                              ),
                              child: MobileBottomNavBar(
                                lenses: navLenses,
                                activeLens: _activeLens,
                                onSelectLens: _selectLens,
                                onOpenDrawer: () =>
                                    shellScaffoldKey.currentState?.openDrawer(),
                              ),
                            ),
                          ),
                        ),
                      ),
                    MobilePeekSheet(onOpenFullView: _switchToEntity),
                  ],
                );
              },
            ),
          },
        ),
      ),
    );
  }
}

/// Desktop chrome beside the rail: the contextual sidebar when the lens owns
/// one, then the canvas with the peek pane beside it.
///
/// The rail and the strip are laid out by the shell itself; this is only the
/// row they leave for the lens' own columns.
class _DesktopWorkspace extends StatelessWidget {
  final WorkspaceLens activeLens;
  final bool showSidebar;
  final ValueChanged<WorkspaceLens> onSelectLens;
  final ValueChanged<WorkspaceEntityRef> onOpenEntity;
  final ValueChanged<WorkspaceEntityRef> onOpenFullView;
  final Widget canvas;

  const _DesktopWorkspace({
    required this.activeLens,
    required this.showSidebar,
    required this.onSelectLens,
    required this.onOpenEntity,
    required this.onOpenFullView,
    required this.canvas,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: SolSpace.sm, bottom: SolSpace.sm),
      child: Row(
        children: [
          _DockedSidebar(
            key: workspaceSidebarDockKey,
            expanded: showSidebar,
            width: SolWorkspaceGeometry.sidebarWidth,
            gutter: SolSpace.sm,
            child: ContextualSidebar(
              activeLens: activeLens,
              onSelectLens: onSelectLens,
              onOpenEntity: onOpenEntity,
            ),
          ),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(SolRadius.md),
              child: canvas,
            ),
          ),
          DesktopPeekPane(onOpenFullView: onOpenFullView),
        ],
      ),
    );
  }
}

/// The sidebar's dock. Its width is the panel's open/closed progress: zero when
/// collapsed, the panel width plus its gutter when fully open.
const Key workspaceSidebarDockKey = ValueKey('workspace-sidebar-dock');

/// The contextual sidebar's dock, animated open and closed.
///
/// Collapsing the rail button is a layout change, not a page change: the panel
/// unfolds from the rail while the canvas grows into the space it gives back.
/// The panel keeps its full width throughout — the slot clips it and the
/// content drifts a few pixels — so the rows slide out from under the rail
/// instead of being squashed as the column narrows.
class _DockedSidebar extends StatefulWidget {
  final bool expanded;
  final double width;
  final double gutter;
  final Widget child;

  const _DockedSidebar({
    super.key,
    required this.expanded,
    required this.width,
    required this.gutter,
    required this.child,
  });

  @override
  State<_DockedSidebar> createState() => _DockedSidebarState();
}

class _DockedSidebarState extends State<_DockedSidebar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: SolMotion.panel,
    value: widget.expanded ? 1 : 0,
  );
  late final CurvedAnimation _progress = CurvedAnimation(
    parent: _controller,
    curve: SolMotion.panelCurve,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Reduce Motion turns the unfold into a cut: the panel is still there or
    // not, it just stops moving.
    _controller.duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : SolMotion.panel;
  }

  @override
  void didUpdateWidget(covariant _DockedSidebar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.expanded == oldWidget.expanded) return;
    if (widget.expanded) {
      _controller.forward();
    } else {
      _controller.reverse();
    }
  }

  @override
  void dispose() {
    _progress.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _progress,
      builder: (context, child) {
        final t = _progress.value;
        // Fully collapsed panels leave the tree: nothing is left to focus,
        // read or hit-test behind the rail.
        if (t == 0) return const SizedBox.shrink();
        return SizedBox(
          width: (widget.width + widget.gutter) * t,
          child: ClipRect(
            child: OverflowBox(
              alignment: Alignment.centerLeft,
              minWidth: widget.width,
              maxWidth: widget.width,
              child: Transform.translate(
                offset: Offset(-SolMotion.panelDrift * (1 - t), 0),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(SolRadius.md),
                  child: child,
                ),
              ),
            ),
          ),
        );
      },
      child: widget.child,
    );
  }
}

/// Zone 1: Slim Lens Rail (56px fixed width) for Desktop and Tablet.
class _SlimLensRail extends ConsumerWidget {
  final WorkspaceLens activeLens;
  final bool sidebarCollapsed;
  final bool showSidebarToggle;
  final ValueChanged<WorkspaceLens> onSelectLens;
  final VoidCallback onToggleSidebar;
  final VoidCallback onOpenOmnibox;
  final ValueChanged<WorkspaceEntityRef> onMailDroppedToTodo;
  final VoidCallback onOpenCreate;

  const _SlimLensRail({
    required this.activeLens,
    required this.sidebarCollapsed,
    required this.showSidebarToggle,
    required this.onSelectLens,
    required this.onToggleSidebar,
    required this.onOpenOmnibox,
    required this.onMailDroppedToTodo,
    required this.onOpenCreate,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final workspace = ref.watch(selectedWorkspaceProvider).value;
    final account = ref.watch(userInfoProvider).value;
    final showIdeask = ref.watch(ideaskEntryVisibleProvider);
    final name = workspace?.name.trim();
    final label = (name == null || name.isEmpty) ? 'SolWatt' : name;

    return Container(
      width: SolWorkspaceGeometry.railWidth,
      color: scheme.surfaceContainerLowest,
      // The rail is the topmost surface of the shell body, so on a phone it —
      // not the lens header below it — owns the status-bar strip.
      child: SafeArea(
        right: false,
        child: Column(
          children: [
            const SizedBox(height: SolSpace.sm),
            // The workspace the app is in: its avatar carries the identity and
            // its name is the tooltip, so the rail keeps one icon of width.
            Tooltip(
              message: 'switchWorkspaceHint'.tr(
                namedArgs: {'workspace': label},
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(SolRadius.sm),
                onTap: () => showWorkspaceSwitcher(context, ref),
                child: SizedBox(
                  width: 40,
                  height: 40,
                  child: Center(
                    child: CloudFileAvatar(
                      file: workspace?.picture,
                      fallbackIcon: Symbols.workspaces_rounded,
                      size: 28,
                      assumeImage: true,
                      borderRadius: workspace?.isIndividual == true
                          ? SolRadius.pillRadius
                          : null,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: SolSpace.sm),
            _RailIconButton(
              icon: WorkspaceLens.mail.icon,
              tooltip: WorkspaceLens.mail.label,
              selected: activeLens == WorkspaceLens.mail,
              onTap: () => onSelectLens(WorkspaceLens.mail),
            ),
            const SizedBox(height: SolSpace.xs),
            // Dragging an email row onto the Ideask rail icon converts it into
            // a task. The drop target goes with the entry it belongs to.
            if (showIdeask) ...[
              DragTarget<WorkspaceEntityRef>(
                onWillAcceptWithDetails: (details) =>
                    details.data.domain == WorkspaceDomain.mail,
                onAcceptWithDetails: (details) =>
                    onMailDroppedToTodo(details.data),
                builder: (context, candidateData, rejectedData) {
                  final hovered = candidateData.isNotEmpty;
                  return _RailIconButton(
                    icon: WorkspaceLens.todo.icon,
                    tooltip: 'todoDropMailTooltip'.tr(),
                    selected: activeLens == WorkspaceLens.todo || hovered,
                    onTap: () => onSelectLens(WorkspaceLens.todo),
                  );
                },
              ),
              const SizedBox(height: SolSpace.xs),
            ],
            _RailIconButton(
              icon: WorkspaceLens.drive.icon,
              tooltip: WorkspaceLens.drive.label,
              selected: activeLens == WorkspaceLens.drive,
              onTap: () => onSelectLens(WorkspaceLens.drive),
            ),
            const SizedBox(height: SolSpace.md),
            if (showIdeask) ...[
              _RailIconButton(
                icon: Symbols.add_rounded,
                tooltip: 'newFolderPageCollection'.tr(),
                selected: false,
                onTap: onOpenCreate,
              ),
              const SizedBox(height: SolSpace.xs),
            ],
            _RailIconButton(
              icon: Symbols.search_rounded,
              tooltip: 'omniboxTooltip'.tr(),
              selected: false,
              onTap: onOpenOmnibox,
            ),
            const Spacer(),
            if (showSidebarToggle)
              _RailIconButton(
                icon: sidebarCollapsed
                    ? Symbols.left_panel_open_rounded
                    : Symbols.left_panel_close_rounded,
                tooltip: sidebarCollapsed
                    ? 'showSidebar'.tr()
                    : 'hideSidebar'.tr(),
                selected: false,
                onTap: onToggleSidebar,
              ),
            _RailIconButton(
              tooltip: WorkspaceLens.profile.label,
              selected: activeLens == WorkspaceLens.profile,
              onTap: () => onSelectLens(WorkspaceLens.profile),
              // The account is a person, so the rail shows the person rather
              // than a generic profile glyph.
              child: AccountAvatar(
                displayName: account?.solWattDisplayName,
                avatarUrl: account?.solWattAvatarUrl,
                radius: 13,
              ),
            ),
            _RailIconButton(
              icon: WorkspaceLens.settings.icon,
              tooltip: WorkspaceLens.settings.label,
              selected: activeLens == WorkspaceLens.settings,
              onTap: () => onSelectLens(WorkspaceLens.settings),
            ),
            const SizedBox(height: SolSpace.sm),
          ],
        ),
      ),
    );
  }
}

class _RailIconButton extends StatelessWidget {
  final IconData? icon;

  /// Custom leading content, used by the profile destination to show the
  /// account avatar in place of an icon.
  final Widget? child;
  final String tooltip;
  final bool selected;
  final VoidCallback onTap;

  const _RailIconButton({
    this.icon,
    this.child,
    required this.tooltip,
    required this.selected,
    required this.onTap,
  }) : assert(icon != null || child != null, 'icon or child is required');

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(SolRadius.sm),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: selected ? scheme.secondaryContainer : Colors.transparent,
            borderRadius: BorderRadius.circular(SolRadius.sm),
          ),
          child: Center(
            child:
                child ??
                Icon(
                  icon,
                  size: 20,
                  fill: selected ? 1 : 0,
                  color: selected
                      ? scheme.onSecondaryContainer
                      : scheme.onSurfaceVariant,
                ),
          ),
        ),
      ),
    );
  }
}
