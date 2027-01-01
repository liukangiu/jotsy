import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:node_diary/ui/app_surface/widgets/app_card_surface.dart';
import 'package:node_diary/ui/settings/widgets/settings_card_group.dart';
import 'package:node_diary/ui/settings/widgets/settings_nav_tile.dart';

import '../../support/expressive_test_theme.dart';

void main() {
  for (final brightness in Brightness.values) {
    testWidgets(
      'settings use distinct icons and calm grouping in $brightness',
      (tester) async {
        final theme = expressiveTestTheme(brightness);
        var taps = 0;
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Scaffold(
              body: SettingsCardGroup(
                title: 'General',
                children: [
                  SettingsNavTile(
                    icon: FontAwesomeIcons.palette,
                    title: 'Appearance',
                    onTap: () => taps++,
                  ),
                  SettingsNavTile(
                    icon: FontAwesomeIcons.toggleOn,
                    title: 'Features',
                    onTap: () => taps++,
                  ),
                ],
              ),
            ),
          ),
        );
        final group = tester.widget<AppCardSurface>(
          find.byType(AppCardSurface),
        );
        expect(group.border, BorderSide.none);
        expect(group.shadow, isFalse);
        final label = tester.widget<Text>(find.text('General'));
        expect(label.style?.fontWeight, FontWeight.w400);
        expect(label.style?.color, theme.colorScheme.onSurfaceVariant);
        final icons = find.byWidgetPredicate(
          (widget) =>
              widget is FaIcon &&
              (widget.icon == const FaIcon(FontAwesomeIcons.palette).icon ||
                  widget.icon == const FaIcon(FontAwesomeIcons.toggleOn).icon),
        );
        expect(icons, findsNWidgets(2));
        Color background(int index) {
          final tile = tester.widget<ListTile>(find.byType(ListTile).at(index));
          final box = tile.leading! as Container;
          return (box.decoration! as BoxDecoration).color!;
        }

        final firstColor = background(0);
        final secondColor = background(1);
        expect(firstColor, isNot(secondColor));
        for (var i = 0; i < 2; i++) {
          final fg = tester.widget<FaIcon>(icons.at(i)).color!;
          final bg = background(i);
          final contrast =
              (fg.computeLuminance() + 0.05) / (bg.computeLuminance() + 0.05);
          expect(contrast, greaterThanOrEqualTo(3));
        }
        await tester.tap(find.text('Appearance'));
        expect(taps, 1);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
