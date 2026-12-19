import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:solwatt/core/network.dart';
import 'package:solar_network_sdk/solar_network_sdk.dart';

final driveInspectorFileProvider =
    NotifierProvider<DriveInspectorFileNotifier, SnCloudFile?>(
      DriveInspectorFileNotifier.new,
    );

class DriveInspectorFileNotifier extends Notifier<SnCloudFile?> {
  @override
  SnCloudFile? build() => null;

  void setFile(SnCloudFile? file) {
    state = file;
  }
}

final driveFileInfoProvider = FutureProvider.autoDispose
    .family<SnCloudFile, String>((ref, fileId) async {
      final driveApi = ref.read(solarNetworkClientProvider).drive;
      return driveApi.getFileInfo(fileId);
    });

final driveFileAclProvider = FutureProvider.autoDispose
    .family<DriveFileAclDetail, String>((ref, fileId) async {
      final client = ref.read(solarNetworkClientProvider);
      return fetchDriveFileAcl(client.dio, fileId);
    });

/// Permission bits mirror the DysonFS ACL mask.
const int drivePermRead = 1;
const int drivePermWrite = 1 << 1;
const int drivePermDelete = 1 << 2;
const int drivePermShare = 1 << 3;
const int drivePermManage = 1 << 4;

const Map<String, int> driveAclRoleMasks = {
  'viewer': drivePermRead,
  'editor': drivePermRead | drivePermWrite,
  'contributor': drivePermRead | drivePermWrite | drivePermDelete,
  'manager':
      drivePermRead |
      drivePermWrite |
      drivePermDelete |
      drivePermShare |
      drivePermManage,
};

int drivePermissionMaskForRole(String role) =>
    driveAclRoleMasks[role] ?? drivePermRead;

String driveAclRoleForMask(int mask) {
  for (final entry in driveAclRoleMasks.entries) {
    if (entry.value == mask) return entry.key;
  }
  return 'custom';
}

Map<String, dynamic> _jsonMap(Object? value) =>
    value is Map ? Map<String, dynamic>.from(value) : const <String, dynamic>{};

List<Map<String, dynamic>> _jsonMapList(Object? value) => value is List
    ? value
          .whereType<Map>()
          .map((entry) => Map<String, dynamic>.from(entry))
          .toList(growable: false)
    : const <Map<String, dynamic>>[];

DateTime? _parseDate(Object? value) =>
    value is String ? DateTime.tryParse(value) : null;

class DriveAclEntry {
  final String? id;
  final String fileId;
  final String subjectType;
  final String subjectId;
  final String effect;
  final int permissions;
  final bool inheritable;
  final DateTime? expiresAt;
  final String? sourceFileId;
  final String? sourceFileName;

  const DriveAclEntry({
    this.id,
    required this.fileId,
    required this.subjectType,
    required this.subjectId,
    required this.effect,
    required this.permissions,
    required this.inheritable,
    this.expiresAt,
    this.sourceFileId,
    this.sourceFileName,
  });

  factory DriveAclEntry.fromJson(Map<String, dynamic> json) => DriveAclEntry(
    id: json['id'] as String?,
    fileId: json['file_id'] as String? ?? '',
    subjectType: json['subject_type'] as String? ?? '',
    subjectId: json['subject_id'] as String? ?? '',
    effect: json['effect'] as String? ?? 'allow',
    permissions: (json['permissions'] as num?)?.toInt() ?? 0,
    inheritable: json['inheritable'] as bool? ?? true,
    expiresAt: _parseDate(json['expires_at']),
    sourceFileId: json['source_file_id'] as String?,
    sourceFileName: json['source_file_name'] as String?,
  );

  bool get isDeny => effect == 'deny';
}

class DriveAclEntryInput {
  final String subjectType;
  final String subjectId;
  final String effect;
  final int? permissions;
  final String? role;
  final bool inheritable;
  final DateTime? expiresAt;

  const DriveAclEntryInput({
    required this.subjectType,
    required this.subjectId,
    required this.effect,
    this.permissions,
    this.role,
    this.inheritable = true,
    this.expiresAt,
  });

  factory DriveAclEntryInput.fromEntry(DriveAclEntry entry) =>
      DriveAclEntryInput(
        subjectType: entry.subjectType,
        subjectId: entry.subjectId,
        effect: entry.effect,
        permissions: entry.permissions,
        inheritable: entry.inheritable,
        expiresAt: entry.expiresAt,
      );

  int get mask =>
      permissions ??
      (role != null ? drivePermissionMaskForRole(role!) : drivePermRead);

  Map<String, dynamic> toJson() => {
    'subject_type': subjectType,
    'subject_id': subjectId,
    'effect': effect,
    if (role != null) 'role': role,
    if (permissions != null) 'permissions': permissions,
    'inheritable': inheritable,
    if (expiresAt != null) 'expires_at': expiresAt!.toUtc().toIso8601String(),
  };
}

class DriveAclEffective {
  final bool readable;
  final bool writable;
  final bool deletable;
  final bool shareable;
  final bool manageable;
  final String visibility;
  final bool inheritAcl;
  final int effectiveMask;
  final String? inheritedFrom;

  const DriveAclEffective({
    required this.readable,
    required this.writable,
    required this.deletable,
    required this.shareable,
    required this.manageable,
    required this.visibility,
    required this.inheritAcl,
    required this.effectiveMask,
    this.inheritedFrom,
  });

  factory DriveAclEffective.fromJson(Map<String, dynamic> json) =>
      DriveAclEffective(
        readable: json['readable'] as bool? ?? false,
        writable: json['writable'] as bool? ?? false,
        deletable: json['deletable'] as bool? ?? false,
        shareable: json['shareable'] as bool? ?? false,
        manageable: json['manageable'] as bool? ?? false,
        visibility: json['visibility'] as String? ?? 'private',
        inheritAcl: json['inherit_acl'] as bool? ?? true,
        effectiveMask: (json['effective_mask'] as num?)?.toInt() ?? 0,
        inheritedFrom: json['inherited_from'] as String?,
      );
}

class DriveFileAclDetail {
  final String fileId;
  final bool inheritAcl;
  final List<DriveAclEntry> direct;
  final List<DriveAclEntry> inherited;
  final DriveAclEffective effective;

  const DriveFileAclDetail({
    required this.fileId,
    required this.inheritAcl,
    required this.direct,
    required this.inherited,
    required this.effective,
  });

  factory DriveFileAclDetail.fromJson(Map<String, dynamic> json) =>
      DriveFileAclDetail(
        fileId: json['file_id'] as String? ?? '',
        inheritAcl: json['inherit_acl'] as bool? ?? true,
        direct: _jsonMapList(
          json['direct'],
        ).map(DriveAclEntry.fromJson).toList(growable: false),
        inherited: _jsonMapList(
          json['inherited'],
        ).map(DriveAclEntry.fromJson).toList(growable: false),
        effective: DriveAclEffective.fromJson(_jsonMap(json['effective'])),
      );
}

Future<DriveFileAclDetail> fetchDriveFileAcl(Dio dio, String fileId) async {
  final response = await dio.get<Map<String, dynamic>>(
    '/drive/files/$fileId/acl',
  );
  final data = response.data;
  if (data == null) {
    throw StateError('Drive returned an empty ACL response.');
  }
  return DriveFileAclDetail.fromJson(data);
}

Future<DriveFileAclDetail> saveDriveFileAcl(
  Dio dio,
  String fileId, {
  required bool inheritAcl,
  required List<DriveAclEntryInput> entries,
}) async {
  final response = await dio.put<Map<String, dynamic>>(
    '/drive/files/$fileId/acl',
    data: {
      'inherit_acl': inheritAcl,
      'entries': entries.map((entry) => entry.toJson()).toList(),
    },
  );
  final data = response.data;
  if (data == null || data['direct'] == null && data['file_id'] == null) {
    return fetchDriveFileAcl(dio, fileId);
  }
  return DriveFileAclDetail.fromJson(data);
}
