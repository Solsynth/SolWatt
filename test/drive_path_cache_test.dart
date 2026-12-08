import 'package:flutter_test/flutter_test.dart';
import 'package:solar_network_sdk/solar_network_sdk.dart';
import 'package:solwatt/drive/screens/file_list.dart';

SnCloudFile _folder(String id, String name) => SnCloudFile(
  id: id,
  accountId: 'acc-1',
  description: null,
  indexed: true,
  isFolder: true,
  isMarkedRecycle: false,
  name: name,
  object: null,
  objectId: null,
  parentId: null,
  resourceIdentifier: 'file:$id',
  storageId: null,
  storageUrl: null,
  mimeType: 'inode/directory',
  applicationType: null,
  usage: null,
  permissionStatus: null,
  uploadedAt: null,
  expiredAt: null,
  updatedAt: DateTime(2026),
  createdAt: DateTime(2026),
  deletedAt: null,
);

SnCloudFile _file(String id, String name) => SnCloudFile(
  id: id,
  accountId: 'acc-1',
  description: null,
  indexed: true,
  isFolder: false,
  isMarkedRecycle: false,
  name: name,
  object: null,
  objectId: null,
  parentId: null,
  resourceIdentifier: 'file:$id',
  storageId: null,
  storageUrl: null,
  mimeType: 'text/plain',
  applicationType: null,
  usage: null,
  permissionStatus: null,
  uploadedAt: null,
  expiredAt: null,
  updatedAt: DateTime(2026),
  createdAt: DateTime(2026),
  deletedAt: null,
);

void main() {
  test('normalizeDrivePath normalizes slashes and empty segments', () {
    expect(normalizeDrivePath(''), '/');
    expect(normalizeDrivePath('/'), '/');
    expect(normalizeDrivePath('///'), '/');
    expect(normalizeDrivePath('Design/Logos/'), '/Design/Logos');
    expect(normalizeDrivePath('/Design//Logos/'), '/Design/Logos');
  });

  test('DriveFolderPathCache scopes entries by workspace and pool', () {
    final cache = DriveFolderPathCache();

    cache.put('ws-1', 'pool-a', '/Design/Logos', 'folder-1');
    cache.put('ws-2', 'pool-a', '/Design/Logos', 'folder-2');
    cache.put(null, null, '/Design/Logos', 'folder-personal');

    expect(cache.get('ws-1', 'pool-a', 'Design/Logos/'), 'folder-1');
    expect(cache.get('ws-2', 'pool-a', '/Design/Logos'), 'folder-2');
    expect(cache.get(null, null, '/Design/Logos'), 'folder-personal');
    expect(cache.get('ws-1', 'pool-b', '/Design/Logos'), isNull);
    expect(cache.get('ws-1', 'pool-a', '/'), isNull);

    cache.clear();
    expect(cache.get('ws-1', 'pool-a', '/Design/Logos'), isNull);
  });

  test('DriveFolderPathCache.rememberChildren caches only valid folders', () {
    final cache = DriveFolderPathCache();

    cache.rememberChildren(
      parentPath: '/Design',
      workspaceId: 'ws-1',
      items: [
        _folder('f-logos', 'Logos'),
        _folder('', 'EmptyId'),
        _file('file-1', 'readme.txt'),
      ],
    );

    expect(cache.get('ws-1', null, '/Design/Logos'), 'f-logos');
    expect(cache.get('ws-1', null, '/Design/EmptyId'), isNull);
    expect(cache.get('ws-1', null, '/Design/readme.txt'), isNull);
  });
}
