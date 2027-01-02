import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:node_diary/core/database/app_database.dart';
import 'package:node_diary/core/services/app_platform.dart';
import 'package:node_diary/core/services/app_service.dart';
import 'package:node_diary/core/services/diary_cover_storage_service.dart';
import 'package:node_diary/core/services/diary_media_storage_service.dart';
import 'package:node_diary/core/services/location_resolver_service.dart';
import 'package:node_diary/core/services/qweather_weather_service.dart';
import 'package:node_diary/l10n/app_localizations.dart';
import 'package:node_diary/ui/diaries/controllers/diary_location_preference.dart';
import 'package:node_diary/ui/diaries/models/diary_location.dart';
import 'package:node_diary/ui/diaries/models/location_resolve_hint.dart';
import 'package:node_diary/ui/diaries/models/weather_resolve_hint.dart';
import 'package:node_diary/ui/diaries/providers/diary_create_prefs_provider.dart';
import 'package:node_diary/ui/diaries/viewmodels/diary_meta_draft_controller.dart';
import 'package:node_diary/ui/diaries/controllers/tag_create_flow.dart';
import 'package:node_diary/ui/home/widgets/home_hint_visibility_scope.dart';

/// 元数据面板的异步动作：选封面、新建标签、改地址层级、自动定位、选用用过
/// 的地点、取天气。
///
/// 发布页与编辑页共用。输入是用户操作与调用方页面的 [BuildContext]；
/// 结果写进 [draft]，进行中的状态经 [locating] / [weatherLoading] /
/// [importingCover] 暴露给面板。副作用：文件选择与复制、写标签表、地址
/// 层级偏好、定位与天气网络请求、轻提示。
///
/// 异步约束：
/// - 每个 await 之后先看 `context.mounted`：页面已销毁时不再读 ref、不写
///   草稿、不弹提示（导入的封面文件删掉，避免孤儿文件）；
/// - 提示一律不等待关闭，loading 在 finally 里立即复位；
/// - 同一动作进行中重复触发直接忽略。
class DiaryMetaActions {
  DiaryMetaActions(
    this._ref, {
    required this.draft,
    this.autoWeatherAfterLocate = false,
    bool Function()? isBusy,
  }) : _isBusy = isBusy ?? _never;

  static bool _never() => false;

  final WidgetRef _ref;
  final DiaryMetaDraftController draft;

  /// 定位成功且天气为空时顺带静默取一次天气。只在发布页开启：编辑旧日记
  /// 时重新定位，不该把今天的天气写进去。
  final bool autoWeatherAfterLocate;

  /// 页面忙碌（如正在写库）时不接受改层级等操作。
  final bool Function() _isBusy;

  final ValueNotifier<bool> locating = ValueNotifier<bool>(false);
  final nearbyPlaces = ValueNotifier<List<DiaryPlaceUsage>>(const []);
  final ValueNotifier<bool> weatherLoading = ValueNotifier<bool>(false);
  final ValueNotifier<bool> importingCover = ValueNotifier<bool>(false);
  bool _disposed = false;

  /// 任一进行中状态变化时通知。
  late final Listenable activity = Listenable.merge(<Listenable>[
    locating,
    weatherLoading,
    importingCover,
  ]);

  /// 选择封面并拷贝到应用私有目录。
  ///
  /// 被替换的旧封面不在这里删除：它可能已写入草稿或数据库，进程在保存前
  /// 被杀会留下坏封面；无人引用后由 DiaryMediaCleanupService 回收。
  Future<void> pickCover(BuildContext context) async {
    if (importingCover.value) return;
    final result = await FilePicker.platform.pickFiles(
      type: FileType.image,
      allowMultiple: false,
    );
    if (result == null || !context.mounted) return;

    final selectedPath = result.files.first.path?.trim();
    if (selectedPath == null || selectedPath.isEmpty) {
      _hint(context, context.l10n.autoT0088);
      return;
    }

    try {
      await setCoverFromFile(context, selectedPath);
    } finally {
      await DiaryMediaStorageService.discardPickerCopy(selectedPath);
    }
  }

  /// 把一张本地图片拷贝到封面私有目录并设为封面，成功返回 true。
  ///
  /// [sourcePath] 只读不删（可能是相册原图）；来源的临时副本由调用方清理。
  /// 正在导入另一张封面时直接返回 false。
  Future<bool> setCoverFromFile(BuildContext context, String sourcePath) async {
    if (importingCover.value) return false;
    _setFlag(importingCover, true);
    try {
      final importedPath = await DiaryCoverStorageService.importCover(
        sourcePath,
      );
      if (!context.mounted) {
        await DiaryCoverStorageService.deleteManagedCover(importedPath);
        return false;
      }
      draft.setCover(importedPath);
      return true;
    } catch (error) {
      debugPrint('Cover import failed: $error');
      if (context.mounted) {
        _hint(context, context.l10n.publishCoverImportFailed);
      }
      return false;
    } finally {
      _setFlag(importingCover, false);
    }
  }

  /// 清除封面；文件同样交给 DiaryMediaCleanupService 按引用回收。
  void clearCover() => draft.setCover(null);

  /// 内联新建标签（[runCreateTagFlow]），成功后自动选中；[initialName]
  /// 预填弹窗里的名称。
  Future<void> createTag(BuildContext context, {String? initialName}) async {
    final tagId = await runCreateTagFlow(
      context,
      _ref.read(appDatabaseProvider),
      initialName: initialName,
    );
    if (tagId == null || !context.mounted) return;
    draft.setTagSelected(tagId, true);
  }

  /// 改地址层级，同时记为新建日记的默认层级（必须在同步阶段读 ref）。
  void changePrecision(DiaryLocationPrecision precision) {
    if (locating.value || _isBusy()) return;
    unawaited(DiaryLocationPreference.remember(_ref, precision));
    draft.setPrecision(precision);
  }

  /// 平台支持且用户开启“自动获取地点与天气”时，才允许发表前补全，或在
  /// 定位、选用带坐标的历史地点后静默请求实时天气。
  bool get _allowsAutoWeather =>
      AppPlatform.supportsAutoLocation &&
      _ref.read(diaryCreatePrefsProvider).autoLocation;

  /// 发表前只补空字段；两个新建入口共用，旧日记不走这里。
  /// 定位、天气共用一个等待上限，超时或失败仍照常发表。
  Future<void> fillMissingContextForPublish(BuildContext context) async {
    try {
      if (_disposed || !context.mounted || !_allowsAutoWeather) return;
      final deadline = DateTime.now().add(const Duration(seconds: 15));
      if (draft.value.location == null) {
        await resolveLocation(context, publishDeadline: deadline);
      }
      if (_disposed || !context.mounted || !_allowsAutoWeather) return;
      if (draft.value.location != null &&
          draft.value.weather == null &&
          draft.value.hasCoordinates &&
          DateTime.now().isBefore(deadline)) {
        await resolveWeather(context, silent: true, publishDeadline: deadline);
      }
    } catch (error) {
      // 元数据补全只是尽力而为，不得让日记发表失败。
      debugPrint('Publish context unavailable: $error');
    }
  }

  static Future<T> _withinPublishDeadline<T>(
    Future<T> future,
    DateTime? deadline,
  ) => deadline == null
      ? future
      : future.timeout(deadline.difference(DateTime.now()));

  /// 自动定位并逆地理解析，按当前层级回填地点。
  /// 发表前的自动补全有总超时，且失败不打断发表；手动定位行为不变。
  Future<void> resolveLocation(
    BuildContext context, {
    DateTime? publishDeadline,
  }) async {
    if (_disposed || locating.value) return;
    final automatic = publishDeadline != null;
    if (automatic && draft.value.location != null) return;
    _setFlag(locating, true);
    var located = false;
    try {
      final service = await _withinPublishDeadline(
        _ref.read(locationResolverServiceProvider.future),
        publishDeadline,
      );
      if (_disposed || !context.mounted) return;
      if (service == null) {
        throw LocationResolveException(
          type: LocationResolveErrorType.missingApiKey,
          message: context.l10n.autoT0204,
        );
      }
      final result = await _withinPublishDeadline(
        service.resolveCurrentLocation(),
        publishDeadline,
      );
      if (_disposed || !context.mounted) return;
      if (automatic && draft.value.location != null) return;
      nearbyPlaces.value = result.nearbyPlaces
          .map(_poiUsage)
          .toList(growable: false);
      draft.applyResolvedLocation(result);
      located = true;
    } on LocationResolveException catch (error) {
      if (automatic) debugPrint('Publish location failed: ${error.type}');
      if (!automatic && context.mounted) {
        _hint(context, locationResolveHint(context.l10n, error.type));
      }
    } catch (error) {
      debugPrint('Location failed: $error');
      if (!automatic && context.mounted) {
        _hint(context, context.l10n.locationUnavailable);
      }
    } finally {
      _setFlag(locating, false);
    }
    if (located &&
        !_disposed &&
        !automatic &&
        context.mounted &&
        autoWeatherAfterLocate &&
        _allowsAutoWeather &&
        draft.value.weather == null) {
      await resolveWeather(context, silent: true);
    }
  }

  DiaryPlaceUsage _poiUsage(ResolvedLocation result) => DiaryPlaceUsage(
    label: DiaryLocationLabel.format(
      result.addressComponent,
      DiaryLocationPrecision.poi,
    )!,
    uses: 0,
    lastUsedAt: DateTime.now(),
    precision: DiaryLocationPrecision.poi.name,
    latitude: result.latitude,
    longitude: result.longitude,
    addressComponent: result.addressComponent,
  );

  Future<List<DiaryPlaceUsage>> searchPlaces(String keyword) async {
    final service = await _ref.read(locationResolverServiceProvider.future);
    if (_disposed || service == null) return const [];
    final components = draft.value.autoAddressComponent;
    final city = components?['city'];
    final results = await service.searchPlaces(
      keyword,
      city: city is String ? city : null,
    );
    return results.map(_poiUsage).toList(growable: false);
  }

  /// 选用一个用过的地点（[DiaryMetaDraftController.applyPlace]），代替一次
  /// 定位：带坐标的地点在发布页允许自动获取地点与天气、且天气还空着时顺带
  /// 静默取天气；关闭该开关后仍保留地点与坐标回填，但不发起天气网络请求。
  ///
  /// 正在定位时忽略：定位结果晚到会把刚选的地点覆盖掉。
  Future<void> selectPlace(BuildContext context, DiaryPlaceUsage place) async {
    if (locating.value) return;
    if (!nearbyPlaces.value.contains(place)) nearbyPlaces.value = const [];
    if (place.uses == 0) {
      unawaited(
        DiaryLocationPreference.remember(_ref, DiaryLocationPrecision.poi),
      );
    }
    draft.applyPlace(place);
    if (place.hasCoordinates &&
        autoWeatherAfterLocate &&
        _allowsAutoWeather &&
        draft.value.weather == null) {
      await resolveWeather(context, silent: true);
    }
  }

  /// 按当前坐标请求实时天气并回填。
  ///
  /// [silent] 用于定位后的自动补天气：失败不打扰用户（手动点按钮时才提示）。
  Future<void> resolveWeather(
    BuildContext context, {
    bool silent = false,
    DateTime? publishDeadline,
  }) async {
    if (_disposed || weatherLoading.value) return;
    if (publishDeadline != null && draft.value.weather != null) return;
    final latitude = draft.value.locationLatitude;
    final longitude = draft.value.locationLongitude;
    if (latitude == null || longitude == null) {
      if (!silent) _hint(context, context.l10n.autoT0092);
      return;
    }

    _setFlag(weatherLoading, true);
    try {
      final service = await _withinPublishDeadline(
        _ref.read(weatherServiceProvider.future),
        publishDeadline,
      );
      if (_disposed || !context.mounted) return;
      if (service == null) {
        throw QWeatherException(
          type: QWeatherErrorType.missingConfig,
          message: context.l10n.autoT0205,
        );
      }
      final settings = await _withinPublishDeadline(
        _ref.read(settingsServiceProvider.future),
        publishDeadline,
      );
      if (_disposed || !context.mounted) return;
      final weather = await _withinPublishDeadline(
        service.fetchNow(
          latitude: latitude,
          longitude: longitude,
          languageCode: settings.appLocaleCode,
        ),
        publishDeadline,
      );
      if (_disposed || !context.mounted) return;
      if (publishDeadline != null &&
          (draft.value.weather != null ||
              draft.value.locationLatitude != latitude ||
              draft.value.locationLongitude != longitude)) {
        return;
      }
      draft.applyWeather(weather);
    } on QWeatherException catch (error) {
      debugPrint('Weather fetch failed: ${error.message}');
      if (!silent && context.mounted) {
        _hint(context, weatherResolveHint(context.l10n, error.type));
      }
    } catch (error) {
      debugPrint('Weather fetch failed: $error');
      if (!silent && context.mounted) {
        _hint(context, context.l10n.weatherApiError);
      }
    } finally {
      _setFlag(weatherLoading, false);
    }
  }

  /// 页面销毁后异步收尾不再写已释放的通知器。
  void _setFlag(ValueNotifier<bool> flag, bool value) {
    if (!_disposed) flag.value = value;
  }

  /// 轻提示不等待关闭：等待会把 finally 里的 loading 复位拖后约 4 秒。
  void _hint(BuildContext context, String message) {
    if (!context.mounted) return;
    unawaited(
      HomeHintVisibilityScope.showTrackedSnackBar(
        context: context,
        snackBar: SnackBar(content: Text(message)),
      ),
    );
  }

  void dispose() {
    _disposed = true;
    locating.dispose();
    nearbyPlaces.dispose();
    weatherLoading.dispose();
    importingCover.dispose();
  }
}
