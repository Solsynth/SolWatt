import 'dart:convert';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:solar_network_foundation/solar_network_foundation.dart';
import 'package:solar_network_sdk/solar_network_sdk.dart';
import 'package:solwatt/accounts/widgets/account/account_picker.dart';
import 'package:solwatt/core/network.dart';
import 'package:solwatt/core/utils/file_icon_utils.dart';
import 'package:solwatt/drive/file_permissions.dart';
import 'package:solwatt/shared/widgets/alert.dart';
import 'package:solwatt/shared/widgets/layouts/sheet_scaffold.dart';
import 'package:url_launcher/url_launcher_string.dart';

String _displayName(IDisplayableCloudFile item) =>
    item.name.isEmpty ? 'untitled'.tr() : item.name;

String _mimeLabel(IDisplayableCloudFile item) {
  if (item.isFolder) return 'folder'.tr();
  return item.mimeType.isEmpty ? 'unknown'.tr() : item.mimeType;
}

String _kindLabel(IDisplayableCloudFile item) {
  if (item.isFolder) return 'folder'.tr();
  final name = item.name.trim();
  final dot = name.lastIndexOf('.');
  if (dot > 0 && dot < name.length - 1) {
    return name.substring(dot + 1).toUpperCase();
  }
  final subtypes = item.mimeType.split('/');
  if (subtypes.length > 1 && subtypes[1].isNotEmpty) {
    return subtypes[1].toUpperCase();
  }
  return 'file'.tr();
}

String _shortHash(String hash) =>
    hash.length > 10 ? '${hash.substring(0, 10)}…' : hash;

String _formatDateTime(BuildContext context, DateTime? value) {
  if (value == null) return '';
  final local = value.toLocal();
  final localizations = MaterialLocalizations.of(context);
  final date = localizations.formatMediumDate(local);
  final time = localizations.formatTimeOfDay(
    TimeOfDay.fromDateTime(local),
    alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
  );
  return '$date · $time';
}

void _copyText(String value, String message) {
  Clipboard.setData(ClipboardData(text: value));
  showSnackBar(message);
}

String _aclSubjectLabel(String subjectType) => switch (subjectType) {
  'account' => 'fileAccessSubjectAccount'.tr(),
  'workspace' => 'fileAccessSubjectWorkspace'.tr(),
  'workspace_role' => 'fileAccessSubjectWorkspaceRole'.tr(),
  'workspace_group' => 'fileAccessSubjectWorkspaceGroup'.tr(),
  'authenticated' => 'fileAccessSubjectAuthenticated'.tr(),
  'public' => 'fileAccessSubjectPublic'.tr(),
  'scope' => 'scope'.tr(),
  _ => subjectType.replaceAll('_', ' '),
};

String _aclRoleLabel(int permissions) {
  final role = driveAclRoleForMask(permissions);
  return switch (role) {
    'viewer' => 'fileAccessViewer'.tr(),
    'editor' => 'fileAccessEditor'.tr(),
    'contributor' => 'fileAccessContributor'.tr(),
    'manager' => 'fileAccessManager'.tr(),
    _ => 'fileAccessCustom'.tr(),
  };
}

class FileInfoSheet extends ConsumerWidget {
  final IDisplayableCloudFile item;
  final VoidCallback? onClose;

  const FileInfoSheet({super.key, required this.item, this.onClose});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final baseFile = item is SnCloudFile ? item as SnCloudFile : null;
    final infoAsync = baseFile == null
        ? null
        : ref.watch(driveFileInfoProvider(baseFile.id));
    final file = infoAsync?.asData?.value ?? baseFile;
    final display = file ?? item;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    final name = _displayName(display);
    final mimeLabel = _mimeLabel(display);
    final kindLabel = _kindLabel(display);
    final hash = display.hash;
    final permissionStatus = file?.permissionStatus;
    final visibility = permissionStatus?.visibility ?? 'private';
    final isPublic = visibility == 'public';
    final canManageAccess =
        file != null && (permissionStatus?.manageable ?? true);
    final exifData = display.fileMeta['exif'];
    final created = file?.createdAt;
    final modified = file?.updatedAt;

    final facts = <Widget>[
      _InfoFactBar(
        label: 'fileId'.tr(),
        value: display.id,
        mono: true,
        copyValue: display.id,
        copyMessage: 'fileIdCopied'.tr(),
      ),
      _InfoFactBar(label: 'fileKind'.tr(), value: kindLabel),
      _InfoFactBar(
        label: 'mimeType'.tr(),
        value: mimeLabel,
        mono: !display.isFolder,
      ),
      if (hash != null && hash.isNotEmpty)
        _InfoFactBar(
          label: 'fileHash'.tr(),
          value: _shortHash(hash),
          mono: true,
          copyValue: hash,
          copyMessage: 'fileHashCopied'.tr(),
        ),
      if (file != null)
        _InfoFactBar(
          label: 'indexed'.tr(),
          value: file.indexed ? 'yes'.tr() : 'no'.tr(),
        ),
      if (file != null && file.accountId.isNotEmpty)
        _InfoFactBar(label: 'owner'.tr(), value: file.accountId, mono: true),
      if (file?.parentId case final parentId? when parentId.isNotEmpty)
        _InfoFactBar(label: 'fileParentId'.tr(), value: parentId, mono: true),
      if (file?.objectId case final objectId? when objectId.isNotEmpty)
        _InfoFactBar(label: 'fileObjectId'.tr(), value: objectId, mono: true),
      if (file?.storageId case final storageId? when storageId.isNotEmpty)
        _InfoFactBar(label: 'fileStorageId'.tr(), value: storageId, mono: true),
      if (file?.usage case final usage? when usage.isNotEmpty)
        _InfoFactBar(label: 'fileUsage'.tr(), value: usage, mono: true),
      if (file?.applicationType case final applicationType?
          when applicationType.isNotEmpty)
        _InfoFactBar(label: 'applicationType'.tr(), value: applicationType),
      if (file?.isFolder == true)
        _InfoFactBar(label: 'children'.tr(), value: '${file!.childrenCount}'),
      if (file?.description case final description? when description.isNotEmpty)
        _InfoFactBar(label: 'description'.tr(), value: description),
      if (created != null)
        _InfoFactBar(
          label: 'fileCreated'.tr(),
          value: _formatDateTime(context, created),
        ),
      if (modified != null)
        _InfoFactBar(
          label: 'fileModified'.tr(),
          value: _formatDateTime(context, modified),
        ),
    ];

    return SheetScaffold(
      onClose: onClose,
      title: Row(
        children: [
          Icon(Symbols.info, color: scheme.primary, size: 22),
          const SizedBox(width: 10),
          Text('fileInfoTitle'.tr()),
        ],
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
              child: Material(
                color: scheme.surfaceContainer,
                borderRadius: BorderRadius.circular(20),
                clipBehavior: Clip.antiAlias,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerHighest.withValues(
                            alpha: 0.6,
                          ),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: file == null
                            ? Icon(
                                Symbols.insert_drive_file,
                                size: 30,
                                color: scheme.primary,
                              )
                            : getFileIcon(file, size: 30, tinyPreview: false),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              mimeLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.8,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Text(
                                    name,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.titleLarge?.copyWith(
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: -0.3,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                IconButton(
                                  tooltip: 'copyToClipboard'.tr(),
                                  padding: EdgeInsets.zero,
                                  visualDensity: VisualDensity.compact,
                                  constraints: const BoxConstraints.tightFor(
                                    width: 28,
                                    height: 28,
                                  ),
                                  icon: Icon(
                                    Symbols.content_copy,
                                    size: 16,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                  onPressed: () => _copyText(
                                    display.name,
                                    'fileNameCopied'.tr(),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                _InfoBadge(
                                  icon: Symbols.data_usage,
                                  label: formatFileSize(display.size),
                                ),
                                if (file != null)
                                  _InfoBadge(
                                    icon: isPublic
                                        ? Symbols.lock_open
                                        : Symbols.lock,
                                    label: visibility.tr(),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            _InfoSectionLabel(title: 'details'.tr()),
            _InfoBarList(children: facts),
            if (file != null) ...[
              _InfoSectionLabel(title: 'fileAccessTitle'.tr()),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Material(
                  color: scheme.surfaceContainer,
                  borderRadius: BorderRadius.circular(16),
                  clipBehavior: Clip.antiAlias,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
                    child: Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: scheme.primaryContainer.withValues(
                              alpha: 0.45,
                            ),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            isPublic ? Symbols.public : Symbols.lock,
                            color: scheme.primary,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isPublic
                                    ? 'fileAccessPublic'.tr()
                                    : 'private'.tr(),
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                isPublic
                                    ? 'fileAccessNotePublic'.tr(
                                        namedArgs: {'name': name},
                                      )
                                    : 'fileAccessNotePrivate'.tr(
                                        namedArgs: {'name': name},
                                      ),
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                  height: 1.35,
                                ),
                              ),
                              if (permissionStatus?.inheritedFrom != null ||
                                  permissionStatus?.readable == false) ...[
                                const SizedBox(height: 4),
                                Text(
                                  [
                                    if (permissionStatus?.inheritedFrom != null)
                                      'inheritedFromParent'.tr(),
                                    if (permissionStatus?.readable == false)
                                      'noReadAccess'.tr(),
                                  ].join(' · '),
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        if (canManageAccess)
                          TextButton(
                            onPressed: () =>
                                _showPermissionManager(context, ref, file),
                            child: Text('manage'.tr()),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
            _InfoSectionLabel(
              title: 'userMetadata'.tr(),
              trailing: file == null
                  ? null
                  : TextButton.icon(
                      onPressed: () => _editUserMetadata(context, ref, file),
                      icon: const Icon(Symbols.edit, size: 16),
                      label: Text('edit'.tr()),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    ),
            ),
            if (display.userMeta.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: _InfoNote(text: 'noUserMetadata'.tr()),
              )
            else
              _InfoBarList(
                children: [
                  for (final entry in display.userMeta.entries)
                    _InfoFactBar(
                      label: entry.key,
                      value: jsonEncode(entry.value),
                      mono: true,
                      copyValue: jsonEncode(entry.value),
                      copyMessage: 'valueCopied'.tr(),
                    ),
                ],
              ),
            if (display.fileMeta.isNotEmpty) ...[
              const SizedBox(height: 8),
              _InfoCollapsibleSection(
                icon: Symbols.data_object,
                title: 'fileMetadata'.tr(),
                children: [
                  for (final entry in display.fileMeta.entries)
                    _InfoFactBar(
                      label: entry.key,
                      value: jsonEncode(entry.value),
                      mono: true,
                      copyValue: jsonEncode(entry.value),
                      copyMessage: 'valueCopied'.tr(),
                    ),
                ],
              ),
            ],
            if (exifData is Map && exifData.isNotEmpty) ...[
              const SizedBox(height: 8),
              _InfoCollapsibleSection(
                icon: Symbols.photo_camera,
                title: 'exifData'.tr(),
                children: [
                  for (final entry in exifData.entries)
                    _InfoFactBar(
                      label: entry.key.contains('-')
                          ? entry.key.split('-').last
                          : '${entry.key}',
                      value: '${entry.value}'.isEmpty
                          ? 'N/A'
                          : '${entry.value}',
                      mono: true,
                      copyValue: '${entry.value}',
                      copyMessage: 'valueCopied'.tr(),
                    ),
                ],
              ),
            ],
            if (!display.isFolder)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: () => launchUrlString(
                      'https://solian.app/files/${display.id}',
                      mode: LaunchMode.externalApplication,
                    ),
                    icon: const Icon(Symbols.launch, size: 16),
                    label: Text('openInBrowser'.tr()),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _showPermissionManager(
    BuildContext context,
    WidgetRef ref,
    SnCloudFile file,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      builder: (context) => FilePermissionEditorSheet(file: file),
    );
    ref.invalidate(driveFileAclProvider(file.id));
    ref.invalidate(driveFileInfoProvider(file.id));
  }

  Future<void> _editUserMetadata(
    BuildContext context,
    WidgetRef ref,
    SnCloudFile file,
  ) async {
    final updated = await showModalBottomSheet<SnCloudFile>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      builder: (context) => _UserMetaEditorSheet(file: file),
    );
    if (updated == null) return;
    final inspector = ref.read(driveInspectorFileProvider);
    if (inspector?.id == file.id) {
      ref.read(driveInspectorFileProvider.notifier).setFile(updated);
    }
    ref.invalidate(driveFileInfoProvider(file.id));
    if (context.mounted) showSnackBar('metadataSaved'.tr());
  }
}

class _InfoBadge extends StatelessWidget {
  final IconData icon;
  final String label;

  const _InfoBadge({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: scheme.onSurfaceVariant),
            const SizedBox(width: 5),
            Text(
              label,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: scheme.onSurface,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoSectionLabel extends StatelessWidget {
  final String title;
  final Widget? trailing;

  const _InfoSectionLabel({required this.title, this.trailing});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 18, 12, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title.toUpperCase(),
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.1,
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

class _InfoBarList extends StatelessWidget {
  final List<Widget> children;

  const _InfoBarList({required this.children});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var index = 0; index < children.length; index++) ...[
            if (index > 0) const SizedBox(height: 2),
            children[index],
          ],
        ],
      ),
    );
  }
}

class _InfoFactBar extends StatelessWidget {
  final String label;
  final String value;
  final bool mono;
  final String? copyValue;
  final String? copyMessage;

  const _InfoFactBar({
    required this.label,
    required this.value,
    this.mono = false,
    this.copyValue,
    this.copyMessage,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final valueStyle = theme.textTheme.bodySmall?.copyWith(
      color: scheme.onSurface,
      fontFamily: mono ? 'monospace' : null,
      fontSize: mono ? 11.5 : null,
      fontWeight: mono ? FontWeight.w500 : FontWeight.w600,
      height: 1.35,
    );

    Widget content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(
            label,
            style: theme.textTheme.labelMedium?.copyWith(
              color: scheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.right,
              style: valueStyle,
            ),
          ),
          if (copyValue != null) ...[
            const SizedBox(width: 6),
            Tooltip(
              message: 'copyToClipboard'.tr(),
              child: Icon(
                Symbols.content_copy,
                size: 14,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );

    return Material(
      color: scheme.surfaceContainerHigh.withValues(alpha: 0.55),
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: copyValue == null
          ? content
          : InkWell(
              onTap: () =>
                  _copyText(copyValue!, copyMessage ?? 'valueCopied'.tr()),
              child: content,
            ),
    );
  }
}

class _InfoNote extends StatelessWidget {
  final String text;

  const _InfoNote({required this.text});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        text,
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
          height: 1.4,
        ),
      ),
    );
  }
}

class _InfoCollapsibleSection extends StatelessWidget {
  final IconData icon;
  final String title;
  final List<Widget> children;

  const _InfoCollapsibleSection({
    required this.icon,
    required this.title,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Material(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: Theme(
          data: theme.copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            tilePadding: const EdgeInsets.symmetric(horizontal: 14),
            childrenPadding: const EdgeInsets.only(bottom: 10),
            leading: Icon(icon, size: 19, color: scheme.onSurfaceVariant),
            title: Text(
              title,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var index = 0; index < children.length; index++) ...[
                      if (index > 0) const SizedBox(height: 2),
                      children[index],
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _UserMetaFieldControllers {
  final TextEditingController key;
  final TextEditingController value;

  _UserMetaFieldControllers(String key, String value)
    : key = TextEditingController(text: key),
      value = TextEditingController(text: value);

  void dispose() {
    key.dispose();
    value.dispose();
  }
}

String _encodeMetaValue(Object? value) =>
    value is String ? value : jsonEncode(value);

Object? _decodeMetaValue(String value) {
  final trimmed = value.trim();
  if (trimmed.isEmpty) return '';
  try {
    return jsonDecode(trimmed);
  } catch (_) {
    return value;
  }
}

class _UserMetaEditorSheet extends ConsumerStatefulWidget {
  final SnCloudFile file;

  const _UserMetaEditorSheet({required this.file});

  @override
  ConsumerState<_UserMetaEditorSheet> createState() =>
      _UserMetaEditorSheetState();
}

class _UserMetaEditorSheetState extends ConsumerState<_UserMetaEditorSheet> {
  final List<_UserMetaFieldControllers> _fields = [];
  final List<_UserMetaFieldControllers> _retired = [];
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    for (final entry in widget.file.userMeta.entries) {
      _fields.add(
        _UserMetaFieldControllers(entry.key, _encodeMetaValue(entry.value)),
      );
    }
    if (_fields.isEmpty) {
      _fields.add(_UserMetaFieldControllers('', ''));
    }
  }

  @override
  void dispose() {
    for (final field in _fields) {
      field.dispose();
    }
    for (final field in _retired) {
      field.dispose();
    }
    super.dispose();
  }

  void _addField() {
    setState(() {
      _fields.add(_UserMetaFieldControllers('', ''));
      _error = null;
    });
  }

  void _removeField(int index) {
    setState(() {
      final removed = _fields.removeAt(index);
      _retired.add(removed);
      if (_fields.isEmpty) {
        _fields.add(_UserMetaFieldControllers('', ''));
      }
      _error = null;
    });
  }

  Future<void> _save() async {
    if (_saving) return;
    final data = <String, dynamic>{};
    for (final field in _fields) {
      final key = field.key.text.trim();
      final rawValue = field.value.text;
      if (key.isEmpty && rawValue.trim().isEmpty) continue;
      if (key.isEmpty) {
        setState(() => _error = 'metadataKeyRequired'.tr());
        return;
      }
      if (data.containsKey(key)) {
        setState(() => _error = 'metadataDuplicateKey'.tr());
        return;
      }
      data[key] = _decodeMetaValue(rawValue);
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final updated = await ref
          .read(solarNetworkClientProvider)
          .drive
          .updateUserMeta(widget.file.id, data);
      if (!mounted) return;
      Navigator.of(context).pop(updated);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = error.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return SheetScaffold(
      heightFactor: 0.78,
      title: Row(
        children: [
          Icon(Symbols.edit_note, color: scheme.primary, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'editUserMetadata'.tr(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var index = 0; index < _fields.length; index++) ...[
                    if (index > 0) const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.fromLTRB(12, 10, 2, 10),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainer,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 2,
                            child: TextField(
                              controller: _fields[index].key,
                              enabled: !_saving,
                              decoration: InputDecoration(
                                labelText: 'metadataKey'.tr(),
                                isDense: true,
                              ),
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 12,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 3,
                            child: TextField(
                              controller: _fields[index].value,
                              enabled: !_saving,
                              minLines: 1,
                              maxLines: 4,
                              decoration: InputDecoration(
                                labelText: 'metadataValue'.tr(),
                                hintText: 'metadataValueHint'.tr(),
                                isDense: true,
                              ),
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 12,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'metadataRemoveEntry'.tr(),
                            visualDensity: VisualDensity.compact,
                            constraints: const BoxConstraints.tightFor(
                              width: 32,
                              height: 32,
                            ),
                            padding: EdgeInsets.zero,
                            onPressed: _saving
                                ? null
                                : () => _removeField(index),
                            icon: Icon(
                              Symbols.close,
                              size: 18,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: _saving ? null : _addField,
                    icon: const Icon(Symbols.add, size: 18),
                    label: Text('metadataAddEntry'.tr()),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      _error!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.error,
                        height: 1.35,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _saving
                          ? null
                          : () => Navigator.of(context).pop(),
                      child: Text('cancel'.tr()),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: _saving ? null : _save,
                      child: _saving
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text('save'.tr()),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class FilePermissionEditorSheet extends HookConsumerWidget {
  final SnCloudFile file;

  const FilePermissionEditorSheet({super.key, required this.file});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final aclAsync = ref.watch(driveFileAclProvider(file.id));
    final workingEntries = useState<List<DriveAclEntryInput>>(const []);
    final inheritAcl = useState(true);
    final loaded = useState(false);
    final saving = useState(false);
    final subjectType = useState('account');
    final subjectIdController = useTextEditingController();
    final effect = useState('allow');
    final role = useState('viewer');
    final addError = useState<String?>(null);

    useEffect(() {
      aclAsync.whenData((detail) {
        if (!loaded.value) {
          workingEntries.value = detail.direct
              .map(DriveAclEntryInput.fromEntry)
              .toList(growable: false);
          inheritAcl.value = detail.inheritAcl;
          loaded.value = true;
        }
      });
      return null;
    }, [aclAsync]);

    final entries = workingEntries.value;
    final publicEntry = entries
        .where((entry) => entry.subjectType == 'public')
        .firstOrNull;
    final publicAccess = publicEntry?.effect == 'allow';
    final grants = entries
        .where((entry) => entry.subjectType != 'public')
        .toList(growable: false);
    final inheritedEntries =
        aclAsync.asData?.value.inherited ?? const <DriveAclEntry>[];
    final effectiveVisibility =
        aclAsync.asData?.value.effective.visibility ??
        file.permissionStatus?.visibility ??
        'private';
    final noteIsPublic = loaded.value
        ? publicAccess
        : effectiveVisibility == 'public';

    void togglePublic(bool value) {
      final rest = entries
          .where((entry) => entry.subjectType != 'public')
          .toList(growable: true);
      workingEntries.value = [
        ...rest,
        DriveAclEntryInput(
          subjectType: 'public',
          subjectId: '',
          effect: value ? 'allow' : 'deny',
          permissions: drivePermRead,
          inheritable: true,
        ),
      ];
    }

    Future<void> pickAccount() async {
      final account = await showModalBottomSheet<SnAccount>(
        context: context,
        isScrollControlled: true,
        useRootNavigator: true,
        builder: (context) =>
            AccountPickerSheet(title: 'fileAccessChooseAccount'.tr()),
      );
      if (account == null) return;
      subjectType.value = 'account';
      subjectIdController.text = account.id;
      addError.value = null;
    }

    void addRule() {
      final type = subjectType.value;
      final needsId = type != 'authenticated';
      final id = needsId ? subjectIdController.text.trim() : '';
      if (needsId && id.isEmpty) {
        addError.value = 'fileAccessInvalidSubject'.tr();
        return;
      }
      final duplicate = workingEntries.value.any(
        (entry) =>
            entry.subjectType == type &&
            entry.subjectId == id &&
            entry.effect == effect.value,
      );
      if (duplicate) {
        addError.value = 'fileAccessDuplicate'.tr();
        return;
      }
      workingEntries.value = [
        ...workingEntries.value,
        DriveAclEntryInput(
          subjectType: type,
          subjectId: id,
          effect: effect.value,
          role: role.value,
          inheritable: true,
        ),
      ];
      subjectIdController.clear();
      addError.value = null;
    }

    Future<void> save() async {
      if (saving.value) return;
      saving.value = true;
      try {
        final client = ref.read(solarNetworkClientProvider);
        await saveDriveFileAcl(
          client.dio,
          file.id,
          inheritAcl: inheritAcl.value,
          entries: workingEntries.value,
        );
        ref.invalidate(driveFileAclProvider(file.id));
        ref.invalidate(driveFileInfoProvider(file.id));
        if (!context.mounted) return;
        saving.value = false;
        Navigator.of(context).pop();
        showSnackBar('fileAccessUpdated'.tr());
      } catch (error) {
        if (!context.mounted) return;
        saving.value = false;
        showSnackBar(error.toString());
      }
    }

    final subjectTypes = const [
      'account',
      'workspace',
      'workspace_role',
      'workspace_group',
      'authenticated',
      'scope',
    ];

    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: scheme.surfaceContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  file.isFolder ? Symbols.folder : Symbols.insert_drive_file,
                  color: scheme.primary,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _displayName(file),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _mimeLabel(file),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 4),
          child: Text(
            noteIsPublic
                ? 'fileAccessNotePublic'.tr(
                    namedArgs: {'name': _displayName(file)},
                  )
                : 'fileAccessNotePrivate'.tr(
                    namedArgs: {'name': _displayName(file)},
                  ),
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
              height: 1.4,
            ),
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (aclAsync.hasError && !loaded.value)
                  _AccessErrorCard(
                    error: aclAsync.error,
                    onRetry: () =>
                        ref.invalidate(driveFileAclProvider(file.id)),
                  )
                else if (!loaded.value)
                  const _AccessLoadingSkeleton()
                else ...[
                  _AccessToggleCard(
                    title: 'fileAccessInherit'.tr(),
                    subtitle: inheritAcl.value
                        ? 'fileAccessInheritOn'.tr()
                        : 'fileAccessInheritOff'.tr(),
                    value: inheritAcl.value,
                    onChanged: saving.value
                        ? null
                        : (value) => inheritAcl.value = value,
                  ),
                  const SizedBox(height: 8),
                  _AccessToggleCard(
                    title: 'fileAccessPublic'.tr(),
                    subtitle: publicAccess
                        ? 'fileAccessPublicOn'.tr()
                        : 'fileAccessPublicOff'.tr(),
                    value: publicAccess,
                    emphasize: true,
                    onChanged: saving.value ? null : togglePublic,
                  ),
                  const SizedBox(height: 18),
                  _PermissionSectionTitle(
                    title: 'fileAccessDirectRules'.tr(),
                    count: grants.length,
                  ),
                  if (grants.isEmpty)
                    _AccessEmptyNote(text: 'fileAccessNoDirectRules'.tr())
                  else
                    _AccessBarList(
                      children: [
                        for (var index = 0; index < grants.length; index++)
                          _AclRuleBar(
                            subjectType: grants[index].subjectType,
                            subjectId: grants[index].subjectId,
                            effect: grants[index].effect,
                            permissions: grants[index].mask,
                            onRemove: saving.value
                                ? null
                                : () {
                                    final next = List.of(workingEntries.value);
                                    final entry = grants[index];
                                    final targetIndex = next.indexOf(entry);
                                    if (targetIndex >= 0) {
                                      next.removeAt(targetIndex);
                                      workingEntries.value = next;
                                    }
                                  },
                          ),
                      ],
                    ),
                  if (inheritedEntries.isNotEmpty) ...[
                    const SizedBox(height: 18),
                    _PermissionSectionTitle(
                      title: 'fileAccessInheritedRules'.tr(),
                      count: inheritedEntries.length,
                    ),
                    _AccessBarList(
                      children: [
                        for (final entry in inheritedEntries)
                          _AclRuleBar(
                            subjectType: entry.subjectType,
                            subjectId: entry.subjectId,
                            effect: entry.effect,
                            permissions: entry.permissions,
                            sourceFileName: entry.sourceFileName,
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 18),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainer,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        DropdownButtonFormField<String>(
                          key: ValueKey('acl-subject-${subjectType.value}'),
                          initialValue: subjectType.value,
                          isExpanded: true,
                          decoration: InputDecoration(
                            labelText: 'fileAccessSubject'.tr(),
                            isDense: true,
                            prefixIcon: Icon(
                              _subjectIcon(subjectType.value),
                              size: 18,
                            ),
                          ),
                          items: [
                            for (final type in subjectTypes)
                              DropdownMenuItem(
                                value: type,
                                child: Text(
                                  _aclSubjectLabel(type),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          onChanged: saving.value
                              ? null
                              : (value) {
                                  if (value == null) return;
                                  subjectType.value = value;
                                  addError.value = null;
                                },
                        ),
                        if (subjectType.value != 'authenticated') ...[
                          const SizedBox(height: 10),
                          TextField(
                            controller: subjectIdController,
                            enabled: !saving.value,
                            decoration: InputDecoration(
                              labelText: 'fileAccessSubjectId'.tr(),
                              isDense: true,
                              suffixIcon: subjectType.value == 'account'
                                  ? IconButton(
                                      tooltip: 'fileAccessChooseAccount'.tr(),
                                      icon: const Icon(
                                        Symbols.person_search,
                                        size: 19,
                                      ),
                                      onPressed: saving.value
                                          ? null
                                          : pickAccount,
                                    )
                                  : null,
                            ),
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 12,
                            ),
                          ),
                        ],
                        const SizedBox(height: 12),
                        _AccessFieldLabel(label: 'fileAccessEffect'.tr()),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            ChoiceChip(
                              label: Text('fileAccessAllow'.tr()),
                              selected: effect.value == 'allow',
                              onSelected: saving.value
                                  ? null
                                  : (_) {
                                      effect.value = 'allow';
                                      addError.value = null;
                                    },
                            ),
                            ChoiceChip(
                              label: Text('fileAccessDeny'.tr()),
                              selected: effect.value == 'deny',
                              onSelected: saving.value
                                  ? null
                                  : (_) {
                                      effect.value = 'deny';
                                      addError.value = null;
                                    },
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        _AccessFieldLabel(label: 'fileAccessRole'.tr()),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            for (final item in const [
                              'viewer',
                              'editor',
                              'contributor',
                              'manager',
                            ])
                              ChoiceChip(
                                label: Text(
                                  _aclRoleLabel(
                                    drivePermissionMaskForRole(item),
                                  ),
                                ),
                                selected: role.value == item,
                                onSelected: saving.value
                                    ? null
                                    : (_) {
                                        role.value = item;
                                        addError.value = null;
                                      },
                              ),
                          ],
                        ),
                        if (addError.value != null) ...[
                          const SizedBox(height: 8),
                          Text(
                            addError.value!,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.error,
                            ),
                          ),
                        ],
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          onPressed: saving.value ? null : addRule,
                          icon: const Icon(Symbols.add, size: 18),
                          label: Text('fileAccessAddRule'.tr()),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );

    return SheetScaffold(
      heightFactor: 0.9,
      title: Row(
        children: [
          Icon(Symbols.lock, color: scheme.primary, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'fileAccessTitle'.tr(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
      child: Column(
        children: [
          Expanded(child: body),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: saving.value
                          ? null
                          : () => Navigator.of(context).pop(),
                      child: Text('cancel'.tr()),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: !loaded.value || saving.value ? null : save,
                      child: saving.value
                          ? Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Text(
                                    'fileAccessSaving'.tr(),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            )
                          : Text('fileAccessSave'.tr()),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AccessToggleCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool value;
  final bool emphasize;
  final ValueChanged<bool>? onChanged;

  const _AccessToggleCard({
    required this.title,
    required this.subtitle,
    required this.value,
    this.emphasize = false,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final activeTint = emphasize && value;
    return Material(
      color: activeTint
          ? Color.alphaBlend(
              scheme.primary.withValues(alpha: 0.12),
              scheme.surfaceContainer,
            )
          : scheme.surfaceContainer,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: value ? scheme.primary : scheme.onSurfaceVariant,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Switch.adaptive(
              value: value,
              onChanged: onChanged,
              activeThumbColor: activeTint ? scheme.primary : null,
            ),
          ],
        ),
      ),
    );
  }
}

class _PermissionSectionTitle extends StatelessWidget {
  final String title;
  final int count;

  const _PermissionSectionTitle({required this.title, required this.count});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Text(
            '$count',
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _AccessEmptyNote extends StatelessWidget {
  final String text;

  const _AccessEmptyNote({required this.text});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainer.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        text,
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _AccessBarList extends StatelessWidget {
  final List<Widget> children;

  const _AccessBarList({required this.children});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var index = 0; index < children.length; index++) ...[
          if (index > 0) const SizedBox(height: 2),
          children[index],
        ],
      ],
    );
  }
}

class _AccessFieldLabel extends StatelessWidget {
  final String label;

  const _AccessFieldLabel({required this.label});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(
      label,
      style: theme.textTheme.labelSmall?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
        fontWeight: FontWeight.w600,
      ),
    );
  }
}

class _AccessErrorCard extends StatelessWidget {
  final Object? error;
  final VoidCallback onRetry;

  const _AccessErrorCard({required this.error, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final detail = error?.toString().trim() ?? '';
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.error.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Symbols.warning, color: scheme.error, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'fileAccessLoadFailed'.tr(),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.error,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          if (detail.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              detail,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.error,
                fontFamily: 'monospace',
                fontSize: 11,
                height: 1.35,
              ),
            ),
          ],
          const SizedBox(height: 8),
          Text(
            'fileAccessLoadHint'.tr(),
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: onRetry,
            icon: const Icon(Symbols.refresh, size: 16),
            label: Text('retry'.tr()),
          ),
        ],
      ),
    );
  }
}

class _AccessLoadingSkeleton extends StatelessWidget {
  const _AccessLoadingSkeleton();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var index = 0; index < 3; index++) ...[
          if (index > 0) const SizedBox(height: 8),
          Container(
            height: 56,
            decoration: BoxDecoration(
              color: scheme.surfaceContainer.withValues(alpha: 0.7),
              borderRadius: BorderRadius.circular(16),
            ),
          ),
        ],
      ],
    );
  }
}

class _InfoTag extends StatelessWidget {
  final String label;
  final Color? color;

  const _InfoTag({required this.label, this.color});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final foreground = color ?? scheme.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: foreground.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: foreground,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _AclRuleBar extends StatelessWidget {
  final String subjectType;
  final String subjectId;
  final String effect;
  final int permissions;
  final String? sourceFileName;
  final VoidCallback? onRemove;

  const _AclRuleBar({
    required this.subjectType,
    required this.subjectId,
    required this.effect,
    required this.permissions,
    this.sourceFileName,
    this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDeny = effect == 'deny';
    return Material(
      color: scheme.surfaceContainerHigh.withValues(alpha: 0.55),
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: EdgeInsets.fromLTRB(10, 8, onRemove != null ? 2 : 10, 8),
        child: Row(
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 120),
              child: _InfoTag(label: _aclSubjectLabel(subjectType)),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    subjectId.isEmpty ? '—' : subjectId,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurface,
                      fontFamily: 'monospace',
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  if (sourceFileName != null && sourceFileName!.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      'fileAccessInheritedFrom'.tr(
                        namedArgs: {'name': sourceFileName!},
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            _InfoTag(
              label: isDeny
                  ? 'fileAccessDeny'.tr()
                  : _aclRoleLabel(permissions),
              color: isDeny ? scheme.error : null,
            ),
            if (onRemove != null)
              IconButton(
                tooltip: 'fileAccessRemoveRule'.tr(),
                onPressed: onRemove,
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(
                  width: 32,
                  height: 32,
                ),
                icon: Icon(
                  Symbols.close,
                  size: 18,
                  color: scheme.onSurfaceVariant,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

IconData _subjectIcon(String subjectType) => switch (subjectType) {
  'account' => Symbols.person,
  'workspace' => Symbols.groups,
  'workspace_role' => Symbols.admin_panel_settings,
  'workspace_group' => Symbols.group,
  'authenticated' => Symbols.verified_user,
  _ => Symbols.key,
};

class FileInspectorSheet extends ConsumerWidget {
  const FileInspectorSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final file = ref.watch(driveInspectorFileProvider);
    if (file == null) {
      return Center(child: Text('noFileSelected'.tr()));
    }
    return FileInfoSheet(
      item: file,
      onClose: () =>
          ref.read(driveInspectorFileProvider.notifier).setFile(null),
    );
  }
}
