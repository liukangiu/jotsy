import 'package:flutter/material.dart';

/// 原生启动页已在屏幕中央绘制品牌图形时，`MainActivity` 传给 Dart 入口的参数。
///
/// 只有 Android 12+ 会传：系统 SplashScreen 把图形画在窗口正中，Flutter 视图
/// 又与窗口全屏对齐，首帧才能在同一位置原样接上。更早的 Android、iOS、桌面
/// 与测试不传，启动层只铺底色，不会凭空冒出一个原生启动页上没有的图形。
const String launchBrandMarkEntrypointArg = '--launch-brand-mark';

/// 品牌图形：从已确认的青绿色图标提取的双流线。
///
/// 与原生闪屏矢量同源：320×320 设计网格、80dp 画布、主题 primary 色。
/// 原生与 Flutter 首帧必须重合，测试校验两端路径和变换。
class LaunchBrandMark extends StatelessWidget {
  const LaunchBrandMark({super.key});

  static const double height = 80;
  static const Size designSize = Size(320, 320);

  /// 从原设计的轮廓采样简化；用相邻点中点构造连续二次曲线。
  static const List<List<Offset>> _contours = <List<Offset>>[
    <Offset>[
      Offset(303, 8),
      Offset(300, 19),
      Offset(289, 38),
      Offset(272, 54),
      Offset(259, 62),
      Offset(236, 72),
      Offset(219, 77),
      Offset(150, 90),
      Offset(116, 100),
      Offset(88, 113),
      Offset(64, 130),
      Offset(47, 147),
      Offset(37, 160),
      Offset(20, 190),
      Offset(9, 223),
      Offset(5, 249),
      Offset(6, 258),
      Offset(7, 258),
      Offset(15, 242),
      Offset(30, 221),
      Offset(50, 202),
      Offset(63, 193),
      Offset(78, 185),
      Offset(99, 177),
      Offset(129, 170),
      Offset(207, 160),
      Offset(230, 155),
      Offset(253, 147),
      Offset(276, 133),
      Offset(290, 119),
      Offset(297, 109),
      Offset(304, 95),
      Offset(310, 74),
      Offset(312, 46),
      Offset(309, 21),
      Offset(305, 8),
    ],
    <Offset>[
      Offset(240, 196),
      Offset(226, 206),
      Offset(214, 212),
      Offset(202, 216),
      Offset(183, 220),
      Offset(131, 225),
      Offset(108, 231),
      Offset(92, 238),
      Offset(73, 251),
      Offset(56, 269),
      Offset(47, 283),
      Offset(41, 296),
      Offset(38, 307),
      Offset(38, 312),
      Offset(40, 312),
      Offset(48, 304),
      Offset(60, 295),
      Offset(86, 282),
      Offset(101, 277),
      Offset(124, 272),
      Offset(173, 265),
      Offset(189, 260),
      Offset(202, 254),
      Offset(216, 244),
      Offset(231, 226),
      Offset(236, 217),
      Offset(241, 203),
      Offset(240, 196),
    ],
  ];

  static Size get size => designSize * (height / designSize.height);

  static Offset _midpoint(Offset a, Offset b) => (a + b) / 2;

  static String _number(double value) => value == value.roundToDouble()
      ? value.toInt().toString()
      : value.toString();

  static String _point(Offset value) =>
      '${_number(value.dx)},${_number(value.dy)}';

  /// 原生和 SVG 路径的规范写法，与 Flutter 曲线使用同一组轮廓点。
  static String get vectorPathData {
    final paths = <String>[];
    for (final points in _contours) {
      final start = _midpoint(points.last, points.first);
      final commands = <String>['M${_point(start)}'];
      for (var i = 0; i < points.length; i++) {
        final point = points[i];
        final next = points[(i + 1) % points.length];
        commands.add('Q${_point(point)} ${_point(_midpoint(point, next))}');
      }
      paths.add('${commands.join(' ')} Z');
    }
    return paths.join(' ');
  }

  static Path pathAtScale(double scale) {
    final path = Path();
    for (final points in _contours) {
      final start = _midpoint(points.last, points.first) * scale;
      path.moveTo(start.dx, start.dy);
      for (var i = 0; i < points.length; i++) {
        final point = points[i] * scale;
        final next =
            _midpoint(points[i], points[(i + 1) % points.length]) * scale;
        path.quadraticBezierTo(point.dx, point.dy, next.dx, next.dy);
      }
      path.close();
    }
    return path;
  }

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: size,
      painter: _LaunchBrandMarkPainter(Theme.of(context).colorScheme.primary),
    );
  }
}

class _LaunchBrandMarkPainter extends CustomPainter {
  _LaunchBrandMarkPainter(this.color);

  final Color color;

  // 图形固定尺寸绘制，轮廓只需构造一次；主题色补间期间逐帧重绘也不再做
  // 路径构造。
  static final Path _path = LaunchBrandMark.pathAtScale(
    LaunchBrandMark.height / LaunchBrandMark.designSize.height,
  );

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPath(_path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_LaunchBrandMarkPainter oldDelegate) =>
      oldDelegate.color != color;
}
