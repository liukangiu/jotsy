part of 'location_resolver_service.dart';

String? _poiText(Object? value) =>
    value is String && value.trim().isNotEmpty ? value.trim() : null;

(List<ResolvedLocation>, String?) _nearbyPoiLocations(
  Object? raw,
  Position position,
  Map<String, Object?> components,
) {
  if (raw is! List) return (const [], null);
  final candidates = <(ResolvedLocation, double, bool, bool)>[];
  final road = components['streetNumber'];
  final street = road is Map ? _poiText(road['street']) : null;
  final number = road is Map ? _poiText(road['number']) : null;
  final names = <String>{};
  for (final item in raw) {
    if (item is! Map) continue;
    final name = _poiText(item['name']);
    final distance = double.tryParse('${item['distance']}');
    if (name == null ||
        distance == null ||
        !distance.isFinite ||
        distance < 0 ||
        distance > 300 ||
        !names.add(name)) {
      continue;
    }
    final type = _poiText(item['type']) ?? '';
    // Prefer meaningful venues to entrances, parking lots and building numbers.
    final auxiliary = RegExp(
      r'停车场|出入口|楼栋|门牌|[东西南北][0-9]*门|\d+[栋幢号楼]',
    ).hasMatch('$name $type');
    final address = _poiText(item['address']);
    final sameAddress =
        street != null &&
        number != null &&
        (address?.contains('$street$number') ?? false);
    candidates.add((
      ResolvedLocation(
        latitude: position.latitude,
        longitude: position.longitude,
        addressComponent: {
          ...components,
          'poiName': name,
          if (_poiText(item['address']) case final address?)
            'poiAddress': address,
        },
      ),
      distance,
      auxiliary,
      sameAddress,
    ));
  }
  candidates.sort((a, b) {
    // Prefer matching addresses, then penalize auxiliary POIs.
    final scoreA = a.$2 + (a.$3 ? 180 : 0) - (a.$4 && !a.$3 ? 350 : 0);
    final scoreB = b.$2 + (b.$3 ? 180 : 0) - (b.$4 && !b.$3 ? 350 : 0);
    return scoreA.compareTo(scoreB);
  });
  final suggested = candidates.where(
    (item) => !item.$3 && (item.$4 || item.$2 <= 80),
  );
  return (
    List.unmodifiable(candidates.take(20).map((item) => item.$1)),
    suggested.isEmpty
        ? null
        : suggested.first.$1.addressComponent['poiName'] as String?,
  );
}

List<ResolvedLocation> _searchPoiLocations(Object? raw) {
  if (raw is! List) return const [];
  final results = <ResolvedLocation>[];
  for (final item in raw) {
    if (item is! Map) continue;
    final name = _poiText(item['name']);
    final coord = _poiText(item['location'])?.split(',');
    if (name == null || coord == null || coord.length != 2) continue;
    final lng = double.tryParse(coord[0]);
    final lat = double.tryParse(coord[1]);
    if (lat == null ||
        lng == null ||
        !lat.isFinite ||
        !lng.isFinite ||
        lat.abs() > 90 ||
        lng.abs() > 180) {
      continue;
    }
    final (wgsLat, wgsLng) = _poiWgs84(lat, lng);
    results.add(
      ResolvedLocation(
        latitude: wgsLat,
        longitude: wgsLng,
        addressComponent: {
          'poiName': name,
          if (_poiText(item['pname']) case final province?)
            'province': province,
          if (_poiText(item['cityname']) case final city?) 'city': city,
          if (_poiText(item['adname']) case final district?)
            'district': district,
          if (_poiText(item['address']) case final address?)
            'poiAddress': address,
        },
      ),
    );
  }
  return List.unmodifiable(results);
}

/// AMap search returns GCJ-02. Iteratively invert the standard offset before
/// storing a selected search result, so existing diary map coordinates remain WGS84.
(double, double) _poiWgs84(double lat, double lng) {
  if (lng < 72.004 || lng > 137.8347 || lat < 0.8293 || lat > 55.8271) {
    return (lat, lng);
  }
  var y = lat;
  var x = lng;
  for (var i = 0; i < 3; i++) {
    final dx = x - 105;
    final dy = y - 35;
    final common =
        (20 * math.sin(6 * dx * math.pi) + 20 * math.sin(2 * dx * math.pi)) *
        2 /
        3;
    final dLat =
        -100 +
        2 * dx +
        3 * dy +
        0.2 * dy * dy +
        0.1 * dx * dy +
        0.2 * math.sqrt(dx.abs()) +
        common +
        (20 * math.sin(dy * math.pi) + 40 * math.sin(dy / 3 * math.pi)) *
            2 /
            3 +
        (160 * math.sin(dy / 12 * math.pi) +
                320 * math.sin(dy * math.pi / 30)) *
            2 /
            3;
    final dLng =
        300 +
        dx +
        2 * dy +
        0.1 * dx * dx +
        0.1 * dx * dy +
        0.1 * math.sqrt(dx.abs()) +
        common +
        (20 * math.sin(dx * math.pi) + 40 * math.sin(dx / 3 * math.pi)) *
            2 /
            3 +
        (150 * math.sin(dx / 12 * math.pi) +
                300 * math.sin(dx / 30 * math.pi)) *
            2 /
            3;
    final rad = y * math.pi / 180;
    const eccentricity = 0.006693421622965943;
    const axis = 6378245.0;
    final magic = 1 - eccentricity * math.pow(math.sin(rad), 2);
    final root = math.sqrt(magic);
    y =
        lat -
        dLat * 180 / (axis * (1 - eccentricity) / (magic * root) * math.pi);
    x = lng - dLng * 180 / (axis / root * math.cos(rad) * math.pi);
  }
  return (y, x);
}
