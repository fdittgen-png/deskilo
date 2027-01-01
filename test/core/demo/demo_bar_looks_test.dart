// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The bar of the Demo belongs to the look of the app: in the dark look it is dark, and in both looks every word and every
// sign in it, with the viewpoints or the question of the reset unfolded, stands out from what is behind it. Words read at
// 4.5:1 and signs at 3:1, on a phone, a tablet and a desk. On a phone with large text a viewpoint is said whole: who the
// person is, what they are here, and the business they belong to where it is not this one.
import 'package:deskilo/app/theme.dart';
import 'package:deskilo/core/demo/demo_examples.dart';
import 'package:deskilo/core/demo/demo_link.dart';
import 'package:deskilo/core/demo/demo_session.dart';
import 'package:deskilo/core/demo/presentation/demo_workspace.dart';
import 'package:deskilo/core/theme/contrast.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrap(BuildContext context, Widget? child) =>
    DemoControls(child: child ?? const SizedBox());

/// The colour painted behind [element]: the nearest one above it, over what lies under that where it lets it through.
Color _behind(Element element) {
  final tints = <Color>[];
  element.visitAncestorElements((above) {
    final tint = switch (above.widget) {
      Ink(decoration: ShapeDecoration(:final color?)) => color,
      Material(:final color?, type: != MaterialType.transparency) => color,
      _ => null,
    };
    if (tint != null) tints.add(tint);
    return tint == null || tint.a < 1;
  });
  return tints.reversed.reduce((under, over) => Color.alphaBlend(over, under));
}

/// Every word and sign of the bar whose contrast is too low.
List<String> _tooFaint(WidgetTester tester) => [
  for (final e
      in find
          .descendant(
            of: find.byType(DemoControls),
            matching: find.byType(RichText),
          )
          .evaluate())
    if (e.widget as RichText case final said)
      if (said.text.style?.color case final ink?)
        if (Contrast.ratio(ink, _behind(e)) case final ratio
            when ratio <
                (said.text.style?.fontFamily == 'MaterialIcons' ? 3 : 4.5))
          '${said.text.toPlainText()} $ratio:1',
];

/// What the choice of a viewpoint does not show of its words.
List<String> _cut(WidgetTester tester) => [
  for (final e
      in find
          .descendant(
            of: find.byType(ChoiceChip),
            matching: find.byType(RichText),
          )
          .evaluate())
    if (e.renderObject case final RenderParagraph said)
      if (said.didExceedMaxLines ||
          !said.softWrap &&
              said.getMaxIntrinsicWidth(double.infinity) > said.size.width + 1)
        said.text.toPlainText(),
];

void main() {
  for (final language in ['de', 'fr']) {
    testWidgets(
      '390 dp, text at 200 %, $language: every viewpoint is said whole',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final container = ProviderContainer();
        addTearDown(container.dispose);
        final shop = DemoExample.shop.link;
        container
            .read(demoSessionControllerProvider.notifier)
            .viewAs(shop.persona!);
        container.read(pendingDemoLinkProvider.notifier).hold(shop);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: DemoWorkspace(
              child: MaterialApp(
                theme: DeskiloTheme.light(),
                locale: Locale(language),
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                supportedLocales: AppLocalizations.supportedLocales,
                home: const Scaffold(body: SizedBox()),
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(textScaler: const TextScaler.linear(2)),
                  child: _wrap(context, child),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(DemoControls.viewAsKey));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('· Atelier du Marché', findRichText: true),
          findsNWidgets(3),
          reason: 'the three who do not belong to the shop',
        );
        expect(_cut(tester), isEmpty);
        // whoever is not on the screen is reached by scrolling the choice
        for (final persona in DemoControls.personas) {
          final chip = find.byKey(DemoControls.viewAsOption(persona));
          await tester.ensureVisible(chip);
          await tester.pumpAndSettle();
          expect(chip.hitTestable(), findsOneWidget, reason: persona.name);
        }
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final look in [ThemeMode.light, ThemeMode.dark]) {
    for (final width in [390.0, 820.0, 1280.0]) {
      testWidgets(
        '${look.name}, ${width.toInt()} dp: the bar has the look of the app, and all of it reads',
        (tester) async {
          tester.view.physicalSize = Size(width, 900);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          final container = ProviderContainer();
          addTearDown(container.dispose);
          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: container,
              child: DemoWorkspace(
                child: MaterialApp(
                  theme: DeskiloTheme.light(),
                  darkTheme: DeskiloTheme.dark(),
                  themeMode: look,
                  localizationsDelegates:
                      AppLocalizations.localizationsDelegates,
                  supportedLocales: AppLocalizations.supportedLocales,
                  home: const Scaffold(body: SizedBox()),
                  builder: _wrap,
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final bar = tester.widget<Material>(
            find
                .descendant(
                  of: find.byType(DemoControls),
                  matching: find.byType(Material),
                )
                .first,
          );
          expect(
            ThemeData.estimateBrightnessForColor(bar.color!),
            look == ThemeMode.dark ? Brightness.dark : Brightness.light,
          );
          expect(
            tester.getSize(find.byWidget(bar)).width,
            width,
            reason: 'nothing of another look stands beside it',
          );
          expect(_tooFaint(tester), isEmpty);

          await tester.tap(find.byKey(DemoControls.viewAsKey));
          await tester.pumpAndSettle();
          expect(
            find.byType(ChoiceChip),
            findsNWidgets(DemoControls.personas.length),
          );
          expect(_tooFaint(tester), isEmpty, reason: 'the viewpoints');

          await tester.tap(find.byKey(DemoControls.resetKey));
          await tester.pumpAndSettle();
          expect(find.byKey(DemoControls.resetConfirmKey), findsOneWidget);
          expect(
            _tooFaint(tester),
            isEmpty,
            reason: 'the question of the reset',
          );
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}
