import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import 'app_diagnostics.dart';
import 'app_platform.dart';

part 'location_device_position.dart';
part 'location_resolver_models.dart';
part 'location_reverse_geocoder.dart';
part 'location_poi.dart';

/// 发布与编辑共用的定位入口：检查前台授权、获取 WGS84 坐标，再解析地址。
/// 短期缓存只在权限与系统开关仍有效时复用；地址失败不写缓存，允许立即重试。
class LocationResolverService {
  const LocationResolverService({
    required this.webApiKey,
    this.webApiSecret = const String.fromEnvironment('AMAP_WEB_API_SECRET'),
  });

  final String webApiKey;
  final String webApiSecret;

  static const Duration _resolvedLocationCacheTtl = Duration(minutes: 2);
  static final Map<(String, String), _ResolvedLocationCacheEntry>
  _resolvedLocationCache = <(String, String), _ResolvedLocationCacheEntry>{};

  @visibleForTesting
  static void debugClearCache() => _resolvedLocationCache.clear();

  /// Search by name even when GPS permission is unavailable.
  Future<List<ResolvedLocation>> searchPlaces(String keyword, {String? city}) {
    final key = webApiKey.trim();
    if (key.isEmpty || keyword.trim().isEmpty) {
      return Future.value(const <ResolvedLocation>[]);
    }
    return _AmapReverseGeocoder(key, webApiSecret.trim()).search(
      keyword.trim(),
      city: city,
    );
  }

  Future<ResolvedLocation> resolveCurrentLocation() async {
    if (!AppPlatform.supportsAutoLocation) {
      throw const LocationResolveException(
        type: LocationResolveErrorType.unsupported,
        message: 'Automatic location is only supported on Android.',
      );
    }

    final key = webApiKey.trim();
    final secret = webApiSecret.trim();
    final cacheKey = (key, secret);
    if (key.isEmpty) {
      throw const LocationResolveException(
        type: LocationResolveErrorType.missingApiKey,
        message: 'Missing AMap web service API key.',
      );
    }

    await _DevicePositionResolver.ensureAccess(requestPermission: true);
    final cached = _resolvedLocationCache[cacheKey];
    if (cached != null && DateTime.now().isBefore(cached.expiresAt)) {
      return cached.location;
    }
    _resolvedLocationCache.remove(cacheKey);

    final position = await _DevicePositionResolver.resolve();
    final regeo = await _AmapReverseGeocoder(key, secret).resolve(position);
    final resolved = ResolvedLocation(
      latitude: position.latitude,
      longitude: position.longitude,
      township: regeo.township,
      formattedAddress: regeo.formattedAddress,
      addressComponent: regeo.addressComponent,
      nearbyPlaces: regeo.nearbyPlaces,
    );
    _resolvedLocationCache[cacheKey] = _ResolvedLocationCacheEntry(
      location: resolved,
      expiresAt: DateTime.now().add(_resolvedLocationCacheTtl),
    );
    return resolved;
  }
}
