import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:node_diary/core/database/app_database.dart';
import 'package:node_diary/core/services/app_service.dart';
import 'package:node_diary/ui/diaries/controllers/diary_meta_actions.dart';
import 'package:node_diary/l10n/app_localizations.dart';
import 'package:node_diary/ui/diaries/viewmodels/diary_meta_draft_controller.dart';
import 'package:node_diary/ui/widgets/expressive_loading_indicator.dart';

import '../../providers/diary_place_history_provider.dart';
import '../../viewmodels/place_history_view.dart';
import 'publish_panel_search_field.dart';
import 'publish_place_row.dart';

/// 面板的“用过的地点”子页：顶部固定的搜索框，下面是用过的地点（最近使用
/// 在前，口径见 `AppDatabase.watchPlaceHistory`）。点一行即选用它
/// （[onSelect]，由面板写进草稿并回到主页）；当前地点所在的一行标为选中。
///
/// 四态：加载中 / 加载失败 / 还没有用过的地点（说明，不显示搜索框）/ 列表
/// （检索没有结果时一行提示）。检索按名称或拼音（[filterPlaces]），检索词只
/// 在本页内存里：子页只在打开时构建，返回或收起面板后清空。
class PublishPlaceHistoryPage extends ConsumerStatefulWidget {
  const PublishPlaceHistoryPage({
    super.key,
    required this.draft,
    required this.enabled,
    required this.actions,
    required this.onSelect,
  });

  final DiaryMetaDraftController draft;
  final DiaryMetaActions actions;

  /// 正在定位时为 false（见 `PublishPlaceHistoryStrip.enabled`）。
  final bool enabled;
  final ValueChanged<DiaryPlaceUsage> onSelect;

  @override
  ConsumerState<PublishPlaceHistoryPage> createState() =>
      _PublishPlaceHistoryPageState();
}

class _PublishPlaceHistoryPageState
    extends ConsumerState<PublishPlaceHistoryPage> {
  final TextEditingController _search = TextEditingController();
  final FocusNode _searchFocus = FocusNode(debugLabel: 'PlaceHistorySearch');
  final ScrollController _scroll = ScrollController();
  String _query = '';
  Timer? _debounce;
  int _searchVersion = 0;
  bool _searching = false;
  bool _searchFailed = false;
  List<DiaryPlaceUsage> _results = const [];

  @override
  void dispose() {
    _debounce?.cancel();
    _searchVersion++;
    _search.dispose();
    _searchFocus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onQueryChanged(String value) {
    _debounce?.cancel();
    final version = ++_searchVersion;
    final keyword = value.trim();
    final online = ref.read(locationResolverServiceProvider).value != null;
    setState(() {
      _query = value;
      _results = const [];
      _searching = online && keyword.isNotEmpty;
      _searchFailed = false;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
    if (!_searching) return;
    _debounce = Timer(const Duration(milliseconds: 400), () async {
      try {
        final results = await widget.actions.searchPlaces(keyword);
        if (!mounted || version != _searchVersion) return;
        setState(() {
          _results = results;
          _searching = false;
        });
      } catch (_) {
        if (!mounted || version != _searchVersion) return;
        setState(() {
          _searchFailed = true;
          _searching = false;
        });
      }
    });
  }

  void _select(DiaryPlaceUsage place) {
    _searchFocus.unfocus();
    widget.onSelect(place);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final history = ref.watch(diaryPlaceHistoryProvider);
    final online = ref.watch(locationResolverServiceProvider).value != null;
    return ListenableBuilder(
      listenable: Listenable.merge([widget.draft, widget.actions.nearbyPlaces]),
      builder: (context, _) {
        final places = history.value ?? const <DiaryPlaceUsage>[];
        final nearby = _query.trim().isEmpty
            ? widget.actions.nearbyPlaces.value
            : _results;
        final recent = filterPlaces(places, _query);
        if (!online && places.isEmpty && !history.isLoading) {
          return const _PlaceHistoryEmpty();
        }
        if (!online && history.isLoading && places.isEmpty) {
          return const Center(child: ExpressiveLoadingIndicator());
        }
        final current = widget.draft.value.location;
        final now = DateTime.now();
        Widget row(DiaryPlaceUsage place, String section) => PublishPlaceRow(
          key: ValueKey('$section${place.label}'),
          place: place,
          selected: place.label == current,
          now: now,
          onTap: widget.enabled ? () => _select(place) : null,
        );
        Widget heading(String label) => Padding(
          padding: const EdgeInsets.fromLTRB(0, 10, 0, 8),
          child: Text(label, style: theme.textTheme.labelLarge),
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: PublishPanelSearchField(
                controller: _search,
                focusNode: _searchFocus,
                onChanged: _onQueryChanged,
                hintText: l10n.placeHistorySearchHint,
              ),
            ),
            Expanded(
              child: ListView(
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                children: [
                  if (nearby.isNotEmpty) ...[
                    heading(
                      _query.trim().isEmpty
                          ? l10n.placeNearbyTitle
                          : l10n.placeHistorySearchHint,
                    ),
                    for (final place in nearby) row(place, 'poi_'),
                  ],
                  if (_searching)
                    const Center(
                      child: SizedBox(
                        width: 20,
                        height: 20,
                        child: ExpressiveLoadingIndicator(),
                      ),
                    ),
                  if (_searchFailed)
                    TextButton(
                      onPressed: () => _onQueryChanged(_query),
                      child: Text(l10n.commonRetry),
                    ),
                  if (recent.isNotEmpty) ...[
                    if (online) heading(l10n.placeHistoryTitle),
                    for (final place in recent) row(place, 'place_row_'),
                  ],
                  if (nearby.isEmpty &&
                      recent.isEmpty &&
                      !_searching &&
                      !_searchFailed)
                    if (_query.trim().isNotEmpty)
                      Text(
                        l10n.placeHistorySearchEmpty(_query.trim()),
                        textAlign: TextAlign.center,
                      )
                    else
                      Text(l10n.placeNearbyEmpty, textAlign: TextAlign.center),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

/// 还没有用过的地点：居中的时钟徽章 + 标题 + 一句说明。
class _PlaceHistoryEmpty extends StatelessWidget {
  const _PlaceHistoryEmpty();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(32, 40, 32, 24),
      child: Column(
        children: <Widget>[
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: colorScheme.secondaryContainer,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: FaIcon(
              FontAwesomeIcons.clockRotateLeft,
              size: 22,
              color: colorScheme.onSecondaryContainer,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            l10n.placeHistoryEmptyTitle,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            l10n.placeHistoryEmptyBody,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}
