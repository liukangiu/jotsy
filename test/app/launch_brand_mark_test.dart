import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:node_diary/app/launch_brand_mark.dart';

/// 原生闪屏矢量：系统闪屏把它画成 288dp 并居中，Flutter 首帧必须与之重合。
const _nativeVectorPath =
    'android/app/src/main/res/drawable/launch_brand_mark.xml';
const double _nativeCanvas = 288;

void main() {
  test('the two strokes remain separate and inside the design grid', () {
    final path = LaunchBrandMark.pathAtScale(1);
    final bounds = path.getBounds();
    expect(bounds.left, greaterThanOrEqualTo(0));
    expect(bounds.top, greaterThanOrEqualTo(0));
    expect(bounds.right, lessThanOrEqualTo(320));
    expect(bounds.bottom, lessThanOrEqualTo(320));
    expect(path.contains(const Offset(180, 130)), isTrue);
    expect(path.contains(const Offset(150, 245)), isTrue);
    expect(path.contains(const Offset(150, 190)), isFalse);
    expect(path.contains(const Offset(0, 0)), isFalse);
  });

  testWidgets('the mark paints at its native size', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Center(child: LaunchBrandMark())),
    );
    expect(tester.getSize(find.byType(LaunchBrandMark)), const Size(80, 80));
  });

  test('native splash, adaptive icon and SVG share the Flutter outline', () {
    final xml = File(_nativeVectorPath).readAsStringSync();
    final scale = LaunchBrandMark.height / LaunchBrandMark.designSize.height;
    final origin = (_nativeCanvas - LaunchBrandMark.size.width) / 2;
    expect(xml, contains('android:width="288dp"'));
    expect(xml, contains('android:height="288dp"'));
    expect(xml, contains('android:viewportWidth="288"'));
    expect(xml, contains('android:viewportHeight="288"'));
    expect(xml, contains('android:scaleX="$scale"'));
    expect(xml, contains('android:scaleY="$scale"'));
    expect(xml, contains('android:translateX="${origin.toInt()}"'));
    expect(xml, contains('android:translateY="${origin.toInt()}"'));
    expect(
      xml,
      contains('android:pathData="${LaunchBrandMark.vectorPathData}"'),
    );

    final foreground = File(
      'android/app/src/main/res/drawable/launcher_brand_foreground.xml',
    ).readAsStringSync();
    expect(
      foreground,
      contains('android:pathData="${LaunchBrandMark.vectorPathData}"'),
    );
    final svg = File('assets/app_icon/app_icon.svg').readAsStringSync();
    expect(svg, contains('d="${LaunchBrandMark.vectorPathData}"'));
  });

  test('the native splash mark takes its color from the splash theme', () {
    // 颜色不写死：默认的 LaunchTheme 与按主题色分档的闪屏主题
    // （launch_splash_themes.xml）各自给 launchBrandMarkColor 赋值。
    final xml = File(_nativeVectorPath).readAsStringSync();
    final fills = RegExp(
      r'android:fillColor="([^"]+)"',
    ).allMatches(xml).map((match) => match.group(1)).toSet();
    expect(fills, <String>{'?attr/launchBrandMarkColor'});
    for (final dir in <String>['values-v31', 'values-night-v31']) {
      expect(
        File('android/app/src/main/res/$dir/styles.xml').readAsStringSync(),
        contains(
          '<item name="launchBrandMarkColor">@color/launch_brand_mark</item>',
        ),
        reason: dir,
      );
    }
  });
}
