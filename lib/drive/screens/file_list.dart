import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:solwatt/core/network.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:solar_network_sdk/solar_network_sdk.dart';

part 'file_list.g.dart';

/// Cached for the session: the storage snapshot reads it through a provider
/// that outlives any single drawer/sheet mount, so an autoDispose provider
/// here would refetch on every meter remount. Refreshed via
/// [invalidateDriveStorageUsage] after drive mutations.
@Riverpod(keepAlive: true)
Future<Map<String, dynamic>?> billingUsage(Ref ref) async {
  final driveApi = ref.read(solarNetworkClientProvider).drive;
  return driveApi.getTotalUsage();
}

final indexedCloudFileListFamilyProvider =
    AsyncNotifierProvider.family<
      IndexedCloudFileListNotifier,
      PaginationState<FileListItem>,
      String
    >(IndexedCloudFileListNotifier.new);

final indexedCloudFileListProvider = indexedCloudFileListFamilyProvider(
  'default',
);

/// Cache-busting token for the Miller-column browser path providers.
class DriveBrowserEpoch extends Notifier<int> {
  DriveBrowserEpoch(this.tabId);
  final String tabId;

  @override
  int build() => 0;

  void bump() => state++;
}

final driveBrowserEpochProvider =
    NotifierProvider.family<DriveBrowserEpoch, int, String>(
      DriveBrowserEpoch.new,
    );

class DriveBrowserPathKey {
  final String path;
  final String? poolId;
  final String? workspaceId;
  final String? order;
  final bool orderDesc;
  final bool? isFolder;
  final String? contentType;
  final String? extension;
  final String? createdAfter;
  final String? createdBefore;
  final String? query;
  final int epoch;

  const DriveBrowserPathKey({
    required this.path,
    this.poolId,
    this.workspaceId,
    this.order,
    this.orderDesc = true,
    this.isFolder,
    this.contentType,
    this.extension,
    this.createdAfter,
    this.createdBefore,
    this.query,
    this.epoch = 0,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DriveBrowserPathKey &&
          path == other.path &&
          poolId == other.poolId &&
          workspaceId == other.workspaceId &&
          order == other.order &&
          orderDesc == other.orderDesc &&
          isFolder == other.isFolder &&
          contentType == other.contentType &&
          extension == other.extension &&
          createdAfter == other.createdAfter &&
          createdBefore == other.createdBefore &&
          query == other.query &&
          epoch == other.epoch;

  @override
  int get hashCode => Object.hash(
    path,
    poolId,
    workspaceId,
    order,
    orderDesc,
    isFolder,
    contentType,
    extension,
    createdAfter,
    createdBefore,
    query,
    epoch,
  );
}

String normalizeDrivePath(String path) {
  final parts = path.split('/').where((part) => part.isNotEmpty).toList();
  if (parts.isEmpty) return '/';
  return '/${parts.join('/')}';
}

/// Session-scoped cache mapping `(workspaceId, poolId, normalizedPath)` to
/// resolved folder IDs. Populated as folders are listed or resolved, and
/// cleared on drive mutations via [invalidateIndexedDriveViews].
class DriveFolderPathCache {
  final Map<String, String> _ids = {};

  String _key(String? workspaceId, String? poolId, String normalizedPath) =>
      '${workspaceId ?? ''}\u0000${poolId ?? ''}\u0000$normalizedPath';

  String? get(String? workspaceId, String? poolId, String path) {
    final normalized = normalizeDrivePath(path);
    if (normalized == '/') return null;
    return _ids[_key(workspaceId, poolId, normalized)];
  }

  void put(String? workspaceId, String? poolId, String path, String folderId) {
    if (folderId.isEmpty) return;
    final normalized = normalizeDrivePath(path);
    if (normalized == '/') return;
    _ids[_key(workspaceId, poolId, normalized)] = folderId;
  }

  void rememberChildren({
    required String parentPath,
    String? workspaceId,
    String? poolId,
    required Iterable<SnCloudFile> items,
  }) {
    final base = normalizeDrivePath(parentPath);
    for (final item in items) {
      if (!item.isFolder || item.id.isEmpty || item.name.isEmpty) continue;
      final childPath = base == '/' ? '/${item.name}' : '$base/${item.name}';
      put(workspaceId, poolId, childPath, item.id);
    }
  }

  void clear() => _ids.clear();
}

final driveFolderPathCacheProvider = Provider<DriveFolderPathCache>(
  (ref) => DriveFolderPathCache(),
);

/// Resolves [path] to its folder ID, starting from the deepest cached prefix
/// in [cache] and recording each resolved segment along the way.
Future<({bool found, String? parentId})> resolveDriveParentId(
  DriveApi driveApi, {
  required String path,
  String? poolId,
  String? workspaceId,
  DriveFolderPathCache? cache,
}) async {
  final parts = path.split('/').where((part) => part.isNotEmpty).toList();
  if (parts.isEmpty) {
    return (found: true, parentId: null);
  }

  String? parentId;
  var startIndex = 0;

  if (cache != null) {
    for (var i = parts.length; i >= 1; i--) {
      final prefixPath = '/${parts.sublist(0, i).join('/')}';
      final cachedId = cache.get(workspaceId, poolId, prefixPath);
      if (cachedId != null) {
        parentId = cachedId;
        startIndex = i;
        break;
      }
    }
  }

  var currentPath = startIndex == 0
      ? ''
      : '/${parts.sublist(0, startIndex).join('/')}';

  for (var i = startIndex; i < parts.length; i++) {
    final part = parts[i];
    final PaginatedResult<SnCloudFile> result;
    if (parentId == null) {
      result = await driveApi.listRootChildren(
        poolId: poolId,
        workspaceId: workspaceId,
        name: part,
        isFolder: true,
        take: 20,
        orderDesc: false,
      );
    } else {
      result = await driveApi.listFolderChildren(
        parentId,
        poolId: poolId,
        workspaceId: workspaceId,
        name: part,
        isFolder: true,
        take: 20,
        orderDesc: false,
      );
    }

    final matchedFolder = result.items
        .where((item) => item.isFolder)
        .where((item) => item.name.toLowerCase() == part.toLowerCase())
        .firstOrNull;
    if (matchedFolder == null || matchedFolder.id.isEmpty) {
      return (found: false, parentId: null);
    }

    parentId = matchedFolder.id;
    currentPath = '$currentPath/$part';
    cache?.put(workspaceId, poolId, currentPath, parentId);
  }

  return (found: true, parentId: parentId);
}

/// Lists folder children for a drive path (used by column browser columns).
final driveBrowserPathProvider = FutureProvider.autoDispose
    .family<List<SnCloudFile>, DriveBrowserPathKey>((ref, key) async {
      final driveApi = ref.read(solarNetworkClientProvider).drive;
      final cache = ref.read(driveFolderPathCacheProvider);

      final resolution = await resolveDriveParentId(
        driveApi,
        path: key.path,
        poolId: key.poolId,
        workspaceId: key.workspaceId,
        cache: cache,
      );
      if (!resolution.found) {
        return const [];
      }
      final parentId = resolution.parentId;

      // Column pages still load a generous first window; epoch bumps re-fetch.
      const columnTake = 200;
      final PaginatedResult<SnCloudFile> result;
      if (parentId == null) {
        result = await driveApi.listRootChildren(
          poolId: key.poolId,
          workspaceId: key.workspaceId,
          order: key.order,
          orderDesc: key.orderDesc,
          query: key.query,
          isFolder: key.isFolder,
          contentType: key.contentType,
          extension: key.extension,
          createdAfter: key.createdAfter,
          createdBefore: key.createdBefore,
          take: columnTake,
        );
      } else {
        result = await driveApi.listFolderChildren(
          parentId,
          poolId: key.poolId,
          workspaceId: key.workspaceId,
          order: key.order,
          orderDesc: key.orderDesc,
          query: key.query,
          isFolder: key.isFolder,
          contentType: key.contentType,
          extension: key.extension,
          createdAfter: key.createdAfter,
          createdBefore: key.createdBefore,
          take: columnTake,
        );
      }
      cache.rememberChildren(
        parentPath: key.path,
        workspaceId: key.workspaceId,
        poolId: key.poolId,
        items: result.items,
      );
      return result.items;
    });

void bumpDriveBrowserEpoch(WidgetRef ref, String tabId) {
  ref.read(driveBrowserEpochProvider(tabId).notifier).bump();
}

/// Invalidates the indexed file list and column-browser caches for a tab.
void invalidateIndexedDriveViews(WidgetRef ref, String tabId) {
  ref.read(driveFolderPathCacheProvider).clear();
  ref.invalidate(indexedCloudFileListFamilyProvider(tabId));
  bumpDriveBrowserEpoch(ref, tabId);
}

class IndexedCloudFileListNotifier
    extends AsyncNotifier<PaginationState<FileListItem>>
    with AsyncPaginationController<FileListItem> {
  final String tabId;
  IndexedCloudFileListNotifier(this.tabId);

  String _currentPath = '/';
  String? _poolId;
  String? _workspaceId;
  String? _query;
  String? _extension;
  String? _contentType;
  bool? _isFolder;
  String? _createdAfter;
  String? _createdBefore;
  String? _order;
  bool _orderDesc = true;

  void setPath(String path) {
    if (_currentPath == path) return;
    _currentPath = path;
    _resetPagination();
    ref.invalidateSelf();
  }

  void _resetPagination() {
    totalCount = null;
    state = AsyncData(
      const PaginationState<FileListItem>(
        items: [],
        isLoading: true,
        isReloading: true,
        totalCount: null,
        hasMore: true,
        cursor: null,
      ),
    );
  }

  void setPool(String? poolId) {
    if (_poolId == poolId) return;
    _poolId = poolId;
    ref.invalidateSelf();
  }

  void setWorkspaceId(String? workspaceId) {
    if (_workspaceId == workspaceId) return;
    _workspaceId = workspaceId;
    ref.invalidateSelf();
  }

  /// Free-text search only (no key:value advanced-search syntax).
  void setQuery(String? query) {
    final normalized = query?.trim();
    final next = (normalized == null || normalized.isEmpty) ? null : normalized;
    if (_query == next) return;
    _query = next;
    ref.invalidateSelf();
  }

  void setOrder(String? order) {
    if (_order == order) return;
    _order = order;
    ref.invalidateSelf();
  }

  void setOrderDesc(bool orderDesc) {
    if (_orderDesc == orderDesc) return;
    _orderDesc = orderDesc;
    ref.invalidateSelf();
  }

  /// Structured filters from the filter bar UI.
  void setStructuredFilters({
    bool? isFolder,
    String? contentType,
    String? extension,
    String? createdAfter,
    String? createdBefore,
    String? order,
    bool? orderDesc,
  }) {
    final nextOrder = order ?? _order;
    final nextOrderDesc = orderDesc ?? _orderDesc;
    if (_isFolder == isFolder &&
        _contentType == contentType &&
        _extension == extension &&
        _createdAfter == createdAfter &&
        _createdBefore == createdBefore &&
        _order == nextOrder &&
        _orderDesc == nextOrderDesc) {
      return;
    }
    _isFolder = isFolder;
    _contentType = contentType;
    _extension = extension;
    _createdAfter = createdAfter;
    _createdBefore = createdBefore;
    _order = nextOrder;
    _orderDesc = nextOrderDesc;
    ref.invalidateSelf();
  }

  static const int pageSize = 50;

  @override
  FutureOr<PaginationState<FileListItem>> build() async {
    final items = await fetch();
    if (!ref.mounted) {
      return PaginationState(
        items: items,
        isLoading: false,
        isReloading: false,
        totalCount: totalCount,
        hasMore: false,
        cursor: null,
      );
    }
    final resolvedTotal = totalCount;
    final more = resolvedTotal == null
        ? items.length >= pageSize
        : items.length < resolvedTotal;
    return PaginationState(
      items: items,
      isLoading: false,
      isReloading: false,
      totalCount: resolvedTotal,
      hasMore: more,
      cursor: null,
    );
  }

  @override
  Future<List<FileListItem>> fetch() async {
    final driveApi = ref.read(solarNetworkClientProvider).drive;
    final cache = ref.read(driveFolderPathCacheProvider);

    final resolution = await resolveDriveParentId(
      driveApi,
      path: _currentPath,
      poolId: _poolId,
      workspaceId: _workspaceId,
      cache: cache,
    );
    if (!resolution.found) {
      totalCount = 0;
      return const [];
    }

    final PaginatedResult<SnCloudFile> result;
    if (resolution.parentId == null) {
      result = await driveApi.listRootChildren(
        offset: fetchedCount,
        workspaceId: _workspaceId,
        take: pageSize,
        query: _query,
        extension: _extension,
        order: _order,
        orderDesc: _orderDesc,
        poolId: _poolId,
        contentType: _contentType,
        isFolder: _isFolder,
        createdAfter: _createdAfter,
        createdBefore: _createdBefore,
      );
    } else {
      result = await driveApi.listFolderChildren(
        resolution.parentId!,
        offset: fetchedCount,
        take: pageSize,
        workspaceId: _workspaceId,
        query: _query,
        extension: _extension,
        order: _order,
        orderDesc: _orderDesc,
        poolId: _poolId,
        contentType: _contentType,
        isFolder: _isFolder,
        createdAfter: _createdAfter,
        createdBefore: _createdBefore,
      );
    }

    cache.rememberChildren(
      parentPath: _currentPath,
      workspaceId: _workspaceId,
      poolId: _poolId,
      items: result.items,
    );
    totalCount = result.totalCount;
    return result.items.map(_toFileListItem).toList();
  }

  FileListItem _toFileListItem(SnCloudFile file) {
    if (file.isFolder) {
      return FileListItem.folder(file);
    }
    return FileListItem.file(file);
  }
}

final unindexedFileListFamilyProvider =
    AsyncNotifierProvider.family<
      UnindexedFileListNotifier,
      PaginationState<FileListItem>,
      String
    >(UnindexedFileListNotifier.new);

final unindexedFileListProvider = unindexedFileListFamilyProvider('default');

class UnindexedFileListNotifier
    extends AsyncNotifier<PaginationState<FileListItem>>
    with AsyncPaginationController<FileListItem> {
  final String tabId;
  UnindexedFileListNotifier(this.tabId);

  String? _poolId;
  String? _workspaceId;
  bool _recycled = false;
  String? _query;
  String? _extension;
  String? _contentType;
  bool? _isFolder;
  String? _createdAfter;
  String? _createdBefore;
  String? _order;
  bool _orderDesc = true;

  void setPool(String? poolId) {
    if (_poolId == poolId) return;
    _poolId = poolId;
    ref.invalidateSelf();
  }

  void setWorkspaceId(String? workspaceId) {
    if (_workspaceId == workspaceId) return;
    _workspaceId = workspaceId;
    ref.invalidateSelf();
  }

  void setRecycled(bool recycled) {
    if (_recycled == recycled) return;
    _recycled = recycled;
    ref.invalidateSelf();
  }

  /// Free-text search only (no key:value advanced-search syntax).
  void setQuery(String? query) {
    final normalized = query?.trim();
    final next = (normalized == null || normalized.isEmpty) ? null : normalized;
    if (_query == next) return;
    _query = next;
    ref.invalidateSelf();
  }

  void setOrder(String? order) {
    if (_order == order) return;
    _order = order;
    ref.invalidateSelf();
  }

  void setOrderDesc(bool orderDesc) {
    if (_orderDesc == orderDesc) return;
    _orderDesc = orderDesc;
    ref.invalidateSelf();
  }

  /// Structured filters from the filter bar UI.
  void setStructuredFilters({
    bool? isFolder,
    String? contentType,
    String? extension,
    String? createdAfter,
    String? createdBefore,
    String? order,
    bool? orderDesc,
  }) {
    final nextOrder = order ?? _order;
    final nextOrderDesc = orderDesc ?? _orderDesc;
    if (_isFolder == isFolder &&
        _contentType == contentType &&
        _extension == extension &&
        _createdAfter == createdAfter &&
        _createdBefore == createdBefore &&
        _order == nextOrder &&
        _orderDesc == nextOrderDesc) {
      return;
    }
    _isFolder = isFolder;
    _contentType = contentType;
    _extension = extension;
    _createdAfter = createdAfter;
    _createdBefore = createdBefore;
    _order = nextOrder;
    _orderDesc = nextOrderDesc;
    ref.invalidateSelf();
  }

  static const int pageSize = 20;

  @override
  FutureOr<PaginationState<FileListItem>> build() async {
    final items = await fetch();
    if (!ref.mounted) {
      return PaginationState(
        items: items,
        isLoading: false,
        isReloading: false,
        totalCount: totalCount,
        hasMore: false,
        cursor: null,
      );
    }
    return PaginationState(
      items: items,
      isLoading: false,
      isReloading: false,
      totalCount: totalCount,
      hasMore: hasMore,
      cursor: cursor,
    );
  }

  @override
  Future<List<FileListItem>> fetch() async {
    final driveApi = ref.read(solarNetworkClientProvider).drive;

    final result = await driveApi.listUnindexedFiles(
      poolId: _poolId,
      workspaceId: _workspaceId,
      recycled: _recycled,
      offset: fetchedCount,
      take: pageSize,
      query: _query,
      extension: _extension,
      order: _order,
      orderDesc: _orderDesc,
      contentType: _contentType,
      isFolder: _isFolder,
      createdAfter: _createdAfter,
      createdBefore: _createdBefore,
    );

    totalCount = result.totalCount;

    return result.items
        .map((file) => FileListItem.unindexedFile(file))
        .toList();
  }
}

/// Purchased-extra-quota breakdown; session-cached like [billingUsage].
@Riverpod(keepAlive: true)
Future<Map<String, dynamic>?> billingQuota(Ref ref) async {
  final driveApi = ref.read(solarNetworkClientProvider).drive;
  return driveApi.getQuota();
}
