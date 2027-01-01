// 开场动画与欢迎页共享的品牌图形拼接舞台。
//
// 双流线图形完全与 `LaunchBrandMark` 同源，外包两层圆角底板、波纹与星点：
// - 开场阶段：居中出现（品牌图形 → 外/内圆角底板 → 轻弹与波纹
//   + 星点 → 字母逐字弹起 + 副标），点按任意处可立即跳过；
// - 欢迎阶段：品牌图形平滑缩放并移到内容列左上角（132 → 72dp），与欢迎正文
//   构成连续共享元素。
// - 系统开启“减少动画”时直接跳过拼接，显示静止终态。

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../app/launch_brand_mark.dart';
import '../../../app/theme/expressive_motion.dart';

/// 品牌图标拼接图层（尺寸固定 132×132，缩放由外层动画驱动）。
class OnboardingBrandMarkTile extends StatelessWidget {
  const OnboardingBrandMarkTile({
    super.key,
    required this.progress,
    this.showDecorations = true,
  });

  /// 拼接进度 0..1（1 为静止终态）。
  final double progress;

  /// 是否在拼接完成时绘制外扩波纹与 6 颗星点（移入欢迎页后可关闭）。
  final bool showDecorations;

  static const double baseSize = 132;

  double _seg(double start, double end) {
    if (progress <= start) return 0;
    if (progress >= end) return 1;
    return (progress - start) / (end - start);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tileInner = Theme.of(context).brightness == Brightness.dark
        ? scheme.surfaceContainerHigh
        : scheme.surfaceContainerLowest;

    final bodyT = Curves.easeOutBack.transform(_seg(0.05, 0.34));
    final bodyOpacity = Curves.easeOut.transform(_seg(0.05, 0.18));

    final tileOuterT = Curves.easeOutBack.transform(_seg(0.42, 0.67));
    final tileOuterOpacity = Curves.easeOut.transform(_seg(0.42, 0.54));
    final tileInnerT = Curves.easeOutBack.transform(_seg(0.45, 0.70));
    final tileInnerOpacity = Curves.easeOut.transform(_seg(0.45, 0.57));

    final settleP = _seg(0.64, 0.84);
    final settleScale = settleP == 0 || settleP == 1
        ? 1.0
        : 1.0 - 0.06 * math.sin(settleP * math.pi * 2) * (1 - settleP);

    final rippleP = _seg(0.66, 0.98);
    final sparkP = _seg(0.67, 0.98);

    return SizedBox(
      width: baseSize,
      height: baseSize,
      child: Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          Transform.scale(
            scale: settleScale,
            child: Stack(
              clipBehavior: Clip.none,
              children: <Widget>[
                if (showDecorations && rippleP > 0 && rippleP < 1)
                  Positioned.fill(
                    child: Opacity(
                      opacity: (1 - rippleP) * 0.45,
                      child: Transform.scale(
                        scale: 1 + rippleP * 1.15,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(30),
                            border: Border.all(color: scheme.primary, width: 2),
                          ),
                        ),
                      ),
                    ),
                  ),
                Positioned.fill(
                  child: Opacity(
                    opacity: tileOuterOpacity,
                    child: Transform.rotate(
                      angle: -0.22 * (1 - tileOuterT),
                      child: Transform.scale(
                        scale: 0.42 + 0.58 * tileOuterT,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: scheme.primaryContainer,
                            borderRadius: BorderRadius.circular(30),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned.fill(
                  child: Padding(
                    padding: const EdgeInsets.all(7),
                    child: Opacity(
                      opacity: tileInnerOpacity,
                      child: Transform.rotate(
                        angle: -0.22 * (1 - tileInnerT),
                        child: Transform.scale(
                          scale: 0.42 + 0.58 * tileInnerT,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: tileInner,
                              borderRadius: BorderRadius.circular(24),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                // 与原生闪屏使用同一轮廓，仅保留原有入场动效。
                Positioned.fill(
                  child: Center(
                    child: Opacity(
                      opacity: bodyOpacity,
                      child: Transform.translate(
                        offset: Offset(0, 34 * (1 - bodyT)),
                        child: Transform.rotate(
                          angle: -0.45 * (1 - bodyT),
                          child: Transform.scale(
                            scale: 0.22 + 0.78 * bodyT,
                            child: const LaunchBrandMark(),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (showDecorations && sparkP > 0 && sparkP < 1)
            ..._buildSparks(scheme, sparkP),
        ],
      ),
    );
  }

  List<Widget> _buildSparks(ColorScheme scheme, double t) {
    final specs = <(double, double, double, bool, Color)>[
      (-22, 16, 8, true, scheme.primary),
      (146, 26, 10, false, scheme.tertiary),
      (150, 104, 6, true, scheme.primary),
      (-26, 98, 10, false, scheme.tertiary),
      (60, -30, 7, true, scheme.tertiary),
      (70, 154, 9, false, scheme.primary),
    ];
    final opacity = t < 0.35 ? (t / 0.35) : (1 - (t - 0.35) / 0.65);
    final scale = t < 0.35
        ? Curves.easeOut.transform(t / 0.35) * 1.15
        : (1 - (t - 0.35) / 0.65) * 1.15;
    return <Widget>[
      for (final (left, top, size, circle, color) in specs)
        Positioned(
          left: left,
          top: top,
          child: Opacity(
            opacity: opacity.clamp(0.0, 1.0),
            child: Transform.rotate(
              angle: t * 2.5,
              child: Transform.scale(
                scale: scale.clamp(0.0, 1.2),
                child: Container(
                  width: size,
                  height: size,
                  decoration: BoxDecoration(
                    color: color,
                    shape: circle ? BoxShape.circle : BoxShape.rectangle,
                    borderRadius: circle ? null : BorderRadius.circular(2),
                  ),
                ),
              ),
            ),
          ),
        ),
    ];
  }
}

/// 开场动画的品牌名 `Jotsy` 逐字弹入与副标浮现。
class OnboardingSplashCaption extends StatelessWidget {
  const OnboardingSplashCaption({
    super.key,
    required this.progress,
    required this.subtitle,
  });

  final double progress;
  final String subtitle;

  static const List<String> _letters = <String>['J', 'o', 't', 's', 'y'];

  double _seg(double start, double end) {
    if (progress <= start) return 0;
    if (progress >= end) return 1;
    return (progress - start) / (end - start);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final subT = Curves.easeOutCubic.transform(_seg(0.84, 1.0));
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            for (var i = 0; i < _letters.length; i += 1)
              _buildLetter(context, _letters[i], i),
          ],
        ),
        const SizedBox(height: 12),
        Opacity(
          opacity: subT,
          child: Transform.translate(
            offset: Offset(0, 14 * (1 - subT)),
            child: Text(
              subtitle,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                letterSpacing: 3.6,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildLetter(BuildContext context, String letter, int index) {
    final start = 0.70 + index * 0.022;
    final t = ExpressiveMotion.spatial.transform(_seg(start, start + 0.16));
    final opacity = Curves.easeOut.transform(_seg(start, start + 0.10));
    final theme = Theme.of(context);
    return Opacity(
      opacity: opacity,
      child: Transform.translate(
        offset: Offset(0, 22 * (1 - t)),
        child: Transform.scale(
          scale: 0.85 + 0.15 * t,
          child: Text(
            letter,
            style: theme.textTheme.displaySmall?.copyWith(
              fontSize: 38,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
              height: 1,
            ),
          ),
        ),
      ),
    );
  }
}

/// 开场 ↔ 欢迎共用舞台：将品牌图标平滑缩放到欢迎页左上角并淡出开场字标。
class OnboardingIntroStage extends StatelessWidget {
  const OnboardingIntroStage({
    super.key,
    required this.isWelcome,
    required this.splashAnimation,
    required this.splashSubtitle,
    required this.skipLabel,
    required this.onSkipSplash,
    required this.welcomeBuilder,
  });

  final bool isWelcome;
  final Animation<double> splashAnimation;
  final String splashSubtitle;
  final String skipLabel;
  final VoidCallback onSkipSplash;
  final WidgetBuilder welcomeBuilder;

  @override
  Widget build(BuildContext context) {
    final moveDuration = ExpressiveMotion.duration(
      context,
      ExpressiveMotion.onboardingBrandTransfer,
    );
    final fadeDuration = ExpressiveMotion.duration(
      context,
      ExpressiveMotion.medium,
    );

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final centerX =
            (constraints.maxWidth - OnboardingBrandMarkTile.baseSize) / 2;
        final centerY =
            (constraints.maxHeight - OnboardingBrandMarkTile.baseSize) / 2 - 56;
        final safeCenterY = centerY.clamp(48.0, double.infinity);
        final captionTop = (safeCenterY + OnboardingBrandMarkTile.baseSize + 28)
            .clamp(190.0, math.max(190.0, constraints.maxHeight - 100))
            .toDouble();

        return Stack(
          fit: StackFit.expand,
          children: <Widget>[
            if (isWelcome) welcomeBuilder(context),
            AnimatedPositioned(
              duration: moveDuration,
              curve: ExpressiveMotion.spatial,
              left: isWelcome ? 24 : centerX,
              top: isWelcome ? 64 : safeCenterY,
              child: IgnorePointer(
                child: AnimatedScale(
                  duration: moveDuration,
                  curve: ExpressiveMotion.spatial,
                  alignment: Alignment.topLeft,
                  scale: isWelcome
                      ? (72 / OnboardingBrandMarkTile.baseSize)
                      : 1,
                  child: AnimatedBuilder(
                    animation: splashAnimation,
                    builder: (BuildContext context, Widget? child) {
                      return OnboardingBrandMarkTile(
                        progress: isWelcome ? 1 : splashAnimation.value,
                        showDecorations: !isWelcome,
                      );
                    },
                  ),
                ),
              ),
            ),
            Positioned(
              left: 24,
              right: 24,
              top: captionTop,
              child: IgnorePointer(
                child: AnimatedOpacity(
                  duration: fadeDuration,
                  curve: ExpressiveMotion.effects,
                  opacity: isWelcome ? 0 : 1,
                  child: AnimatedBuilder(
                    animation: splashAnimation,
                    builder: (BuildContext context, Widget? child) {
                      return OnboardingSplashCaption(
                        progress: splashAnimation.value,
                        subtitle: splashSubtitle,
                      );
                    },
                  ),
                ),
              ),
            ),
            if (!isWelcome)
              Positioned.fill(
                child: Semantics(
                  button: true,
                  label: skipLabel,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onSkipSplash,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
