// SPDX-License-Identifier: AGPL-3.0-or-later
//
// In-app help: the wiki user guide compiled into offline assets by
// tool/build_help.dart and rendered natively. The screen is reachable
// from Settings for every member, follows the app language, and the
// compiled assets stay free of raw wiki HTML. Widget tests inject small
// markdown through the helpContent seam — decoding the real screenshot
// assets would leave image timers pending.
import 'dart:async';

import 'dart:io';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/links/link_launcher.dart';
import 'package:deskilo/features/help/presentation/help_assets.dart';
import 'package:deskilo/features/help/presentation/screens/help_screen.dart';
import 'package:deskilo/features/help/providers/help_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:markdown_widget/markdown_widget.dart';
import 'package:visibility_detector/visibility_detector.dart';

import '../../helpers/mock_providers.dart';

const _fakeGuide = '# User Guide\n\n'
    '## 1. Getting started\n\nWelcome to the help.\n\n'
    '## 2. Booking\n\nTap a free seat.\n';

Override _helpOverride() => helpContentProvider.overrideWith(
      (ref, languageCode) async => _fakeGuide,
    );

void main() {
  setUpAll(() {
    // markdown_widget wraps blocks in VisibilityDetector (TOC tracking),
    // whose batching timer would otherwise survive the test body.
    VisibilityDetectorController.instance.updateInterval = Duration.zero;
  });

  testWidgets('help opens from settings on the guide site, in the app language',
      (tester) async {
    final opened = <Uri>[];
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...standardTestOverrides(),
          _helpOverride(),
          linkLauncherProvider.overrideWithValue((uri) async {
            opened.add(uri);
            return true;
          }),
        ],
        child: const DeskiloApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();

    // #1307 — Help opens the Help & about section at the foot of Settings.
    await tester.scrollUntilVisible(find.byKey(const ValueKey('settings-help')), 200,
        scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('settings-help')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('settings-help')));
    await tester.pumpAndSettle();

    expect(opened.single.toString(),
        startsWith('https://fdittgen-png.github.io/deskilo/guide/'));
  });

  testWidgets('a plain member reaches /help directly (no guard)',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [...standardTestOverrides(), _helpOverride()],
        child: const DeskiloApp(),
      ),
    );
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(Scaffold).first);
    unawaited(GoRouter.of(context).push('/help'));
    await tester.pumpAndSettle();

    expect(find.byType(HelpScreen), findsOneWidget);
  });

  testWidgets('?topic= jumps to the first heading containing the fragment '
      '(case-insensitive) — #606', (tester) async {
    // A guide long enough that the jump actually has to scroll.
    final guide = StringBuffer('# User Guide\n');
    for (var i = 1; i <= 20; i++) {
      guide
        ..writeln('\n## Section $i\n')
        ..writeln(List.filled(15, 'Body line for section $i.').join('\n\n'));
    }
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...standardTestOverrides(),
          helpContentProvider
              .overrideWith((ref, languageCode) async => guide.toString()),
        ],
        child: const DeskiloApp(),
      ),
    );
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(Scaffold).first);
    unawaited(GoRouter.of(context).push('/help?topic=section 18'));
    await tester.pumpAndSettle();

    expect(find.byType(HelpScreen), findsOneWidget);
    final position = tester
        .state<ScrollableState>(
          find
              .descendant(
                of: find.byType(MarkdownWidget),
                matching: find.byType(Scrollable),
              )
              .first,
        )
        .position;
    expect(position.pixels, greaterThan(0));
  });

  testWidgets('a topic matching nothing stays at the top and never crashes',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [...standardTestOverrides(), _helpOverride()],
        child: const DeskiloApp(),
      ),
    );
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(Scaffold).first);
    unawaited(GoRouter.of(context).push('/help?topic=zzz-no-such-heading'));
    await tester.pumpAndSettle();

    expect(find.byType(HelpScreen), findsOneWidget);
    expect(find.textContaining('Getting started', findRichText: true),
        findsWidgets);
    final position = tester
        .state<ScrollableState>(
          find
              .descendant(
                of: find.byType(MarkdownWidget),
                matching: find.byType(Scrollable),
              )
              .first,
        )
        .position;
    expect(position.pixels, 0);
  });

  test('every supported locale maps to its own asset, others fall back', () {
    expect(helpAssetFor('fr'), 'assets/help/fr.md');
    expect(helpAssetFor('de'), 'assets/help/de.md');
    expect(helpAssetFor('es'), 'assets/help/es.md');
    expect(helpAssetFor('it'), 'assets/help/it.md');
    expect(helpAssetFor('en'), 'assets/help/en.md');
    expect(helpAssetFor('pt'), 'assets/help/en.md');
  });

  test('compiled help assets exist for all locales and contain no wiki HTML',
      () {
    for (final locale in helpLocales) {
      final file = File('assets/help/$locale.md');
      expect(file.existsSync(), isTrue, reason: 'missing $locale.md');
      final text = file.readAsStringSync();
      expect(text, startsWith('#'));
      // The compile step must have rewritten every HTML img and <p> tag.
      expect(text.contains('<img'), isFalse, reason: '$locale: raw <img>');
      expect(text.contains('<p>'), isFalse, reason: '$locale: raw <p>');
      // Images resolve into the bundled asset folder, and each referenced
      // image actually ships.
      expect(text, contains('![](assets/help/images/'));
      final refs = RegExp(r'!\[\]\((assets/help/images/[^)]+)\)')
          .allMatches(text)
          .map((m) => m[1]!);
      for (final ref in refs) {
        expect(File(ref).existsSync(), isTrue, reason: '$locale: $ref missing');
      }
    }
  });
}
