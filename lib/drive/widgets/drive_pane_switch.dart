import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:solwatt/drive/widgets/file_list_view.dart' show FileListMode;
import 'package:solwatt/theme.dart';

/// The Drive lens has two panes, not two lenses: cloud folders and service
/// attachments. Choosing one retargets the open drive browser. The desktop
/// sidebar and the phone switcher sheet both carry it.
///
/// Rendered as a borderless tonal track with a filled selection pill so it
/// separates states by surface tone rather than outlines or vertical rules.
class DrivePaneSwitch extends StatelessWidget {
  final FileListMode mode;
  final ValueChanged<FileListMode> onSelect;

  const DrivePaneSwitch({
    super.key,
    required this.mode,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(SolRadius.sm),
      ),
      child: Row(
        children: [
          Expanded(
            child: _PaneSegment(
              label: 'cloudFiles'.tr(),
              icon: Symbols.folder_rounded,
              selected: mode == FileListMode.normal,
              onTap: () => onSelect(FileListMode.normal),
            ),
          ),
          const SizedBox(width: 2),
          Expanded(
            child: _PaneSegment(
              label: 'assets'.tr(),
              icon: Symbols.inventory_2_rounded,
              selected: mode == FileListMode.unindexed,
              onTap: () => onSelect(FileListMode.unindexed),
            ),
          ),
        ],
      ),
    );
  }
}

class _PaneSegment extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _PaneSegment({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final foreground = selected
        ? scheme.onSecondaryContainer
        : scheme.onSurfaceVariant;
    final radius = BorderRadius.circular(SolRadius.sm - 2);

    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          color: selected ? scheme.secondaryContainer : Colors.transparent,
          borderRadius: radius,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: radius,
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: SolSpace.sm,
                vertical: 7,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    icon,
                    size: 15,
                    fill: selected ? 1 : 0,
                    color: foreground,
                  ),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: foreground,
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
