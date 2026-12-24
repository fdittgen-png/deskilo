// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4921 -- the Me design language's tokens are measured, not hoped (docs/design/ME_DESIGN_LANGUAGE.md §5.1, §10.1):
// every text pair reads at 4.5:1 and every boundary, focus ring and source hue at 3:1 in both schemes; the ThemeData the
// Me layer wears passes the app's contrast audit and carries Me's colours as the personal table; a business keeps its hue
// on every device; and every motion token collapses to zero under reduced motion.
import 'package:deskilo/app/theme.dart';
import 'package:deskilo/core/theme/contrast.dart';
import 'package:deskilo/core/theme/contrast_audit.dart';
import 'package:deskilo/core/theme/entity_hues.dart';
import 'package:deskilo/core/theme/personal_theme.dart';
import 'package:deskilo/core/ui/me_kit/me_theme.dart';
import 'package:deskilo/core/ui/me_kit/me_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final (name, t) in [('light', MeTokens.light), ('dark', MeTokens.dark)]) {
    test('$name: text pairs read at 4.5:1', () {
      for (final (pair, fg, bg) in t.textPairs) {
        expect(Contrast.ratio(fg, bg), greaterThanOrEqualTo(4.5), reason: '$name $pair');
      }
    });

    test('$name: boundaries, the focus ring and the source hues read at 3:1', () {
      for (final (pair, fg, bg) in t.componentPairs) {
        expect(Contrast.ratio(fg, bg), greaterThanOrEqualTo(3.0), reason: '$name $pair');
      }
    });

    test('$name: eight distinct source hues', () {
      expect(t.sourceHues, hasLength(8));
      expect(t.sourceHues.toSet(), hasLength(8));
    });
  }

  test('a business keeps its hue: the index is a stable function of its id', () {
    expect(EntityHues.indexOf('ws-1'), EntityHues.indexOf('ws-1'));
    expect(EntityHues.indexOf(''), 0);
    final indexes = {for (var i = 0; i < 64; i++) EntityHues.indexOf('workspace-$i')};
    expect(indexes, hasLength(8), reason: 'the hash spreads ids over every hue');
    expect(MeTokens.light.sourceHueOf('ws-1'), MeTokens.light.sourceHues[EntityHues.indexOf('ws-1')]);
  });

  group('the Me layer theme', () {
    final themes = {
      'light': meThemeFrom(DeskiloTheme.light(brand: MeTokens.light.accent)),
      'dark': meThemeFrom(DeskiloTheme.dark(brand: MeTokens.light.accent)),
    };
    for (final MapEntry(key: name, value: theme) in themes.entries) {
      test('$name: every pair the app reads passes AA', () {
        final failures = auditThemeContrast(theme);
        expect(failures, isEmpty, reason: '$name: ${failures.join('; ')}');
      });

      test('$name: carries Me tokens, and the personal table in Me colours', () {
        final t = MeTokens.forBrightness(theme.brightness);
        expect(theme.extension<MeTokens>(), same(t));
        final personal = theme.extension<PersonalTheme>()!;
        expect(personal.primary, t.accent);
        expect(personal.canvas, t.canvas);
        expect(theme.colorScheme.primary, t.accent);
        expect(theme.scaffoldBackgroundColor, t.canvas);
      });
    }
  });

  testWidgets('every motion token is zero under reduced motion', (tester) async {
    late List<Duration> on, off;
    List<Duration> read(BuildContext c) => [
      MeMotion.tapOf(c),
      MeMotion.quickOf(c),
      MeMotion.standardOf(c),
      MeMotion.emphasisOf(c),
      MeMotion.celebrateOf(c),
    ];
    await tester.pumpWidget(Builder(builder: (c) {
      on = read(c);
      return const SizedBox();
    }));
    await tester.pumpWidget(MediaQuery(
      data: const MediaQueryData(disableAnimations: true),
      child: Builder(builder: (c) {
        off = read(c);
        return const SizedBox();
      }),
    ));
    expect(on, everyElement(greaterThan(Duration.zero)));
    expect(off, everyElement(Duration.zero));
  });
}
