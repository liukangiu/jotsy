import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

/// 设置首页分组里的导航行：圆角色块图标 + 标题 + 可选副标题，行尾可带
/// 当前值（如语言）或标记（如“新版本”），最后是 `angleRight`。
///
/// 放在 `SettingsCardGroup` 里使用，卡片表面（经典 / 玻璃）由分组负责，这
/// 里不画背景。标题与副标题取 listTileTheme，与分组里的开关行同一字阶。
/// 副标题只写当前状态或内容概括（DESIGN.md §5.3），只是进入一个列表的行
/// 不写副标题。
class SettingsNavTile extends StatelessWidget {
  const SettingsNavTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.subtitleColor,
    this.value,
    this.badge,
    required this.onTap,
  });

  final FaIconData icon;
  final String title;
  final String? subtitle;

  /// 副标题的强调色（如局域网同步有待确认的同步时用 `error`），为空时取
  /// listTileTheme 的副标题颜色。
  final Color? subtitleColor;

  /// 行尾显示的当前值（灰色小字，在箭头之前）。
  final String? value;

  /// 行尾显示在箭头之前的标记（如“新版本”胶囊），在 [value] 之后。
  final Widget? badge;

  /// 设置服务等依赖还没就绪时可以为空：行照常显示，只是点了没有反应。
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final (iconBackground, iconForeground) = _iconColors(
      colors,
      icon,
      highContrast: MediaQuery.highContrastOf(context),
    );
    final subtitle = this.subtitle;
    final value = this.value;
    Widget buildTile(double? maxValueWidth) => ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      leading: Container(
        width: 36,
        height: 36,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: iconBackground,
          borderRadius: BorderRadius.circular(12),
        ),
        child: FaIcon(icon, size: 16, color: iconForeground),
      ),
      title: Text(title),
      subtitle: subtitle == null
          ? null
          : Text(
              subtitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: subtitleColor == null
                  ? null
                  : TextStyle(color: subtitleColor),
            ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (value != null) ...<Widget>[
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxValueWidth ?? 140),
              child: Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(width: 8),
          ],
          if (badge != null) ...<Widget>[badge!, const SizedBox(width: 8)],
          FaIcon(
            FontAwesomeIcons.angleRight,
            size: 14,
            color: colors.onSurfaceVariant.withValues(alpha: 0.6),
          ),
        ],
      ),
      onTap: onTap,
    );
    if (value == null) return buildTile(null);
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        // 行尾值按行宽按比例封顶并单行省略，避免很长的日记本 / 章节名把
        // ListTile 撑爆（narrow 320dp 屏上会触发 trailing 越界断言）。
        final maxWidth = constraints.hasBoundedWidth
            ? (constraints.maxWidth * 0.38).clamp(60.0, 220.0)
            : 140.0;
        return buildTile(maxWidth);
      },
    );
  }

  /// 为常用入口分配语义色；灰阶主题与未知图标沿用原主题色。
  /// 仅调整小图标色块，明暗模式均选择对比度较高的主题前景。
  static (Color, Color) _iconColors(
    ColorScheme scheme,
    FaIconData icon, {
    required bool highContrast,
  }) {
    final hue = switch (icon) {
      FontAwesomeIcons.palette => 258.0,
      FontAwesomeIcons.language => 210.0,
      FontAwesomeIcons.moon => 232.0,
      FontAwesomeIcons.toggleOn => 155.0,
      FontAwesomeIcons.tableCellsLarge => 195.0,
      FontAwesomeIcons.penNib => 215.0,
      FontAwesomeIcons.layerGroup => 35.0,
      FontAwesomeIcons.filePen => 210.0,
      FontAwesomeIcons.tags => 173.0,
      FontAwesomeIcons.faceSmile => 35.0,
      FontAwesomeIcons.book => 258.0,
      FontAwesomeIcons.squareCheck => 145.0,
      FontAwesomeIcons.trashCan => 215.0,
      FontAwesomeIcons.database => 210.0,
      FontAwesomeIcons.chartPie => 35.0,
      FontAwesomeIcons.wifi => 195.0,
      FontAwesomeIcons.lock => 155.0,
      FontAwesomeIcons.wandMagicSparkles => 278.0,
      FontAwesomeIcons.plug => 173.0,
      FontAwesomeIcons.circleInfo => 215.0,
      _ => null,
    };
    if (highContrast ||
        hue == null ||
        HSLColor.fromColor(scheme.primary).saturation < 0.05) {
      return (scheme.primaryContainer, scheme.onPrimaryContainer);
    }
    final dark = scheme.brightness == Brightness.dark;
    final background = HSLColor.fromAHSL(
      1,
      hue,
      0.48,
      dark ? 0.30 : 0.35,
    ).toColor();
    final foreground = dark ? scheme.onSurface : scheme.surfaceContainerLowest;
    return (background, foreground);
  }
}
