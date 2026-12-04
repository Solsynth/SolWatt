// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'file_list.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Cached for the session: the storage snapshot reads it through a provider
/// that outlives any single drawer/sheet mount, so an autoDispose provider
/// here would refetch on every meter remount. Refreshed via
/// [invalidateDriveStorageUsage] after drive mutations.

@ProviderFor(billingUsage)
final billingUsageProvider = BillingUsageProvider._();

/// Cached for the session: the storage snapshot reads it through a provider
/// that outlives any single drawer/sheet mount, so an autoDispose provider
/// here would refetch on every meter remount. Refreshed via
/// [invalidateDriveStorageUsage] after drive mutations.

final class BillingUsageProvider
    extends
        $FunctionalProvider<
          AsyncValue<Map<String, dynamic>?>,
          Map<String, dynamic>?,
          FutureOr<Map<String, dynamic>?>
        >
    with
        $FutureModifier<Map<String, dynamic>?>,
        $FutureProvider<Map<String, dynamic>?> {
  /// Cached for the session: the storage snapshot reads it through a provider
  /// that outlives any single drawer/sheet mount, so an autoDispose provider
  /// here would refetch on every meter remount. Refreshed via
  /// [invalidateDriveStorageUsage] after drive mutations.
  BillingUsageProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'billingUsageProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$billingUsageHash();

  @$internal
  @override
  $FutureProviderElement<Map<String, dynamic>?> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<Map<String, dynamic>?> create(Ref ref) {
    return billingUsage(ref);
  }
}

String _$billingUsageHash() => r'3d4105d8484b5a73b90207331e9e00a9a06bbf32';

/// Purchased-extra-quota breakdown; session-cached like [billingUsage].

@ProviderFor(billingQuota)
final billingQuotaProvider = BillingQuotaProvider._();

/// Purchased-extra-quota breakdown; session-cached like [billingUsage].

final class BillingQuotaProvider
    extends
        $FunctionalProvider<
          AsyncValue<Map<String, dynamic>?>,
          Map<String, dynamic>?,
          FutureOr<Map<String, dynamic>?>
        >
    with
        $FutureModifier<Map<String, dynamic>?>,
        $FutureProvider<Map<String, dynamic>?> {
  /// Purchased-extra-quota breakdown; session-cached like [billingUsage].
  BillingQuotaProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'billingQuotaProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$billingQuotaHash();

  @$internal
  @override
  $FutureProviderElement<Map<String, dynamic>?> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<Map<String, dynamic>?> create(Ref ref) {
    return billingQuota(ref);
  }
}

String _$billingQuotaHash() => r'a455d5b56dcb43644ed1adbacbd1b64f3ceb7eb6';
