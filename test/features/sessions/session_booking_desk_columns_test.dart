// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5233 -- Classes at the desk (1366 and 1636, in English and in the longer German, and with enlarged text): a time
// range stays on one line, a room and a teacher are named whole, a class whose teacher is not named says so, and no row
// is announced as a progress bar; the places are said in words, and each act (book, join the list, cancel, leave the
// list) is a button named with its word, its class and its day. On a phone (360, 390) the cards keep every class.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/demo/data/demo_sessions.dart';
import 'package:deskilo/core/locale/locale_controller.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/class_book.dart';
import '../../helpers/mock_providers.dart';

class _Chosen extends LocaleController {
  _Chosen(this.locale);
  final Locale locale;
  @override
  Future<Locale?> build() async => locale;
}

class _At implements Clock {
  const _At();
  @override
  DateTime now() => kTestNow;
}

Finder _key(String k) => find.byKey(ValueKey(k));

/// Classes at [width], in [locale], on the Demo's book at the tests' time.
Future<DemoSessionBooking> _pump(
  WidgetTester tester, {
  required double width,
  Locale locale = const Locale('en'),
  double textScale = 1,
}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final book = classBook(() => kTestNow);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(sessionBooking: book, clock: const _At()),
        enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet()),
        localeControllerProvider.overrideWith(() => _Chosen(locale)),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  unawaited(GoRouter.of(tester.element(find.byType(Scaffold).first)).push(Routes.sessionBooking));
  await tester.pumpAndSettle();
  return book;
}

/// Whether the text under [key] is drawn whole: as wide as it would be on one line, or no wider than its cell.
bool _whole(WidgetTester tester, String key) {
  final p = tester.renderObject<RenderParagraph>(find.descendant(of: _key(key), matching: find.byType(RichText)));
  return !p.didExceedMaxLines;
}

/// Whether the text under [key] is on one line.
bool _oneLine(WidgetTester tester, String key) {
  final p = tester.renderObject<RenderParagraph>(find.descendant(of: _key(key), matching: find.byType(RichText)));
  return p.getMaxIntrinsicWidth(double.infinity) <= p.size.width + 0.5;
}

/// Every semantics node of the page.
List<SemanticsNode> _nodes(WidgetTester tester) {
  final all = <SemanticsNode>[];
  void walk(SemanticsNode n) {
    all.add(n);
    n.visitChildren((c) {
      walk(c);
      return true;
    });
  }

  walk(tester.binding.renderViews.first.owner!.semanticsOwner!.rootSemanticsNode!);
  return all;
}

void main() {
  for (final (width, locale, scale) in const [
    (1366.0, Locale('en'), 1.0),
    (1636.0, Locale('en'), 1.0),
    (1366.0, Locale('de'), 1.0),
    (1636.0, Locale('en'), 1.3),
  ]) {
    testWidgets('#5233 at $width in ${locale.languageCode} at ${scale}x: time, room and teacher read whole', (tester) async {
      await _pump(tester, width: width, locale: locale, textScale: scale);
      final l10n = lookupAppLocalizations(locale);
      for (final id in ['demo-session-yoga-1', 'demo-session-pilates-1']) {
        expect(_oneLine(tester, 'session-time-$id'), isTrue, reason: 'the time range of $id on one line');
        expect(_whole(tester, 'session-room-$id'), isTrue, reason: 'the room of $id named whole');
        expect(_whole(tester, 'session-teacher-$id'), isTrue, reason: 'the teacher of $id named whole');
      }
      expect(
        tester.widget<Text>(_key('session-teacher-demo-session-pilates-1')).data,
        l10n.sessionBookingTeacherNotNamed,
        reason: 'a teacher not shown is said, never a blank',
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('#5233 at 1366 no row is a progress bar; each act is a button named with its class and day', (tester) async {
    final semantics = tester.ensureSemantics();
    await _pump(tester, width: 1366);
    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(
      _nodes(tester).where((n) => n.role == SemanticsRole.progressBar),
      isEmpty,
      reason: 'the places bar is drawn, not announced',
    );
    // available, full and booked as the page opens; queued once the person joined a full class's list
    await tester.tap(_key('session-book-demo-session-pilates-2'));
    await tester.pumpAndSettle();
    String label(String key) => tester.getSemantics(_key(key)).label;
    bool button(String key) => tester.getSemantics(_key(key)).flagsCollection.isButton;
    for (final (key, word) in [
      ('session-book-demo-session-yoga-1', l10n.sessionBookingBook),
      ('session-book-demo-session-pilates-1', l10n.sessionBookingJoinList),
      ('session-cancel-demo-session-pilates-2', l10n.sessionBookingLeaveList),
    ]) {
      expect(button(key), isTrue, reason: '$key is a button');
      expect(label(key), startsWith('$word: '), reason: '$key says its act');
      expect(label(key), matches(RegExp(r': [^,]+, .*\d{4}, \d{2}:\d{2}–\d{2}:\d{2}')), reason: '$key names its class and day');
    }
    final booked = find.byWidgetPredicate((w) => w is TextButton && '${w.key}'.contains('session-cancel-demo-session-yoga'));
    expect(booked, findsWidgets, reason: 'the Demo person holds a place');
    expect(tester.getSemantics(booked.first).label, startsWith('${l10n.sessionBookingCancel}: Yoga flow, '));
    expect(label('session-cancel-demo-session-pilates-2'), isNot(tester.getSemantics(booked.first).label));
    semantics.dispose();
  });

  for (final width in const [360.0, 390.0]) {
    testWidgets('#5233 at $width every class is a card with its act, and the count of all is kept', (tester) async {
      await _pump(tester, width: width);
      // the page's own window: the All chip says as many classes as its days together
      int countOf(Element chip) => int.parse(
        tester.widget<Text>(find.descendant(of: find.byWidget(chip.widget), matching: find.descendant(
          of: find.byType(CircleAvatar), matching: find.byType(Text)))).data!,
      );
      final chips = find.byWidgetPredicate((w) => w is ChoiceChip && '${w.key}'.contains('class-date-')).evaluate();
      final all = chips.where((c) => '${c.widget.key}'.contains('class-date-null')).single;
      final days = chips.where((c) => c != all).toList();
      expect(days, isNotEmpty);
      expect(countOf(all), days.fold<int>(0, (n, c) => n + countOf(c)), reason: 'the All chip counts every class');
      expect(_key('session-demo-session-yoga-1'), findsOneWidget);
      expect(_key('session-book-demo-session-yoga-1'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
