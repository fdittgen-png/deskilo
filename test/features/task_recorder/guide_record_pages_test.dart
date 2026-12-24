// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A recording goes on across the page of one record, and the player knows
// such a page by its pattern: never by the id that stands in its address.
import 'dart:convert';

import 'package:deskilo/features/task_recorder/data/recorder_store.dart';
import 'package:deskilo/features/task_recorder/domain/action_registry.dart';
import 'package:deskilo/features/task_recorder/domain/coverage_manifest.dart';
import 'package:deskilo/features/task_recorder/domain/page_catalogue.dart';
import 'package:deskilo/features/task_recorder/domain/task_recording_codec.dart';
import 'package:deskilo/features/task_recorder/guide/app_guides.dart';
import 'package:deskilo/features/task_recorder/guide/guide_session.dart';
import 'package:deskilo/features/task_recorder/providers/recorder_alive.dart';
import 'package:deskilo/features/task_recorder/providers/recorder_providers.dart';
import 'package:deskilo/l10n/app_localizations_de.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo/l10n/app_localizations_es.dart';
import 'package:deskilo/l10n/app_localizations_fr.dart';
import 'package:deskilo/l10n/app_localizations_it.dart';
import 'package:deskilo_task_recording/task_recording.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/memory_recorder_log_backend.dart';
import 'fixtures/guide_player_app.dart';
import 'fixtures/recording_fixtures.dart';

/// Every page of one record that the app registers.
final List<String> recordPages = [
  for (final route in uiRoutes)
    if (route.contains('/:')) route,
];

/// An address of [pattern] with an id that must never be written down.
const secretId = 'SECRET-4711';
String addressOf(String pattern) => pattern
    .split('/')
    .map((part) => part.startsWith(':') ? secretId : part)
    .join('/');

const quotes = '/money/quotes';
const quote = '/money/quotes/:id';
const quotePages = [quotes, quote, '$quote/edit', '/members', '/me'];

/// A finder by the key of a control or of a part of the pane.
Finder keyed(String key) => find.byKey(ValueKey(key));

/// The router of the app under test.
GoRouter routerOf(WidgetTester tester) =>
    GoRouter.of(tester.element(find.byType(Scaffold).first));

/// Starts a guide of one step on [page], the button of the form.
void startOn(ProviderContainer c, String page) => c
    .read(guideSessionProvider.notifier)
    .start(
      guideOf([
        performStep('g1', RecorderActions.uiTap, buttonKey, destination: page),
      ]),
    );

void main() {
  test('R10 the app has pages of one record, each with its kind', () {
    expect(recordPages.length, greaterThanOrEqualTo(27));
    for (final page in recordPages) {
      expect(pageCatalogue.recordOf(page), isNotNull, reason: page);
    }
    for (final l10n in [
      AppLocalizationsEn(),
      AppLocalizationsDe(),
      AppLocalizationsFr(),
      AppLocalizationsEs(),
      AppLocalizationsIt(),
    ]) {
      for (final kind in RecordKind.values) {
        expect(
          l10n.guideHostOpenRecord(kind.name),
          isNot(l10n.guideHostOpenRecord('')),
          reason: '${l10n.localeName} ${kind.name}',
        );
        expect(
          l10n.guideRecordKind(kind.name),
          isNot(l10n.guideRecordKind('')),
        );
      }
    }
  });

  test('R10 a file says 4 only for what is new, and 3 keeps its rules', () {
    String written(String page) => encodeGuideText(
      guideOf([
        performStep('g1', RecorderActions.uiTap, buttonKey, destination: page),
      ]),
    );
    final plain = written('/members');
    expect(plain, contains('"schema_version": 3'));
    String as(String text, int schema) =>
        text.replaceFirst(RegExp('"schema_version": .'), '"schema_version": $schema');
    expect(decodeGuideText(as(plain, 4)).accepted, isTrue);
    expect(decodeGuideText(written(quote)).accepted, isTrue);
    expect(decodeGuideText(as(written(quote), 3)).accepted, isFalse);
  });

  for (final page in recordPages) {
    test('R10 a recording goes on across $page', () async {
      final recorder = fixtureController(
        RecorderStore(
          backend: MemoryRecorderLogBackend(),
          namespace: canaryNamespace,
        ),
        StepClock(),
      );
      await recorder.start(scope: canaryScope);
      recorder
        ..setPage(page)
        ..record(RecorderActions.uiOpenScreen, target: page)
        ..annotate('Read it');
      final recording = (await recorder.stop())!;
      expect(recording.endReason, RecordingEndReason.stopped);
      expect(recording.steps.map((s) => s.page), [page, page]);

      final written = encodeRecordingText(recording);
      expect((jsonDecode(written) as Map)['schema_version'], 4);
      expect(decodeRecordingText(written).recording, isNotNull);

      final guide = compileGuide(recording);
      final guideText = encodeGuideText(guide);
      expect((jsonDecode(guideText) as Map)['schema_version'], 4);
      expect(
        decodeGuideText(guideText).guide!.steps.map((s) => s.destination),
        [page, page],
      );
    });
  }

  testWidgets('R10 the address the router matched gives the pattern, and no id '
      'is written', (tester) async {
    final c = await pumpPlayer(tester, pages: quotePages);
    c.read(recorderOpenedProvider.notifier).open();
    await tester.pumpAndSettle();
    final recorder = c.read(recorderControllerProvider);
    await recorder.start(scope: canaryScope);
    routerOf(tester).go('${addressOf(quote)}?note=$secretId');
    await settleGuide(tester);
    await tester.tap(keyed(buttonKey));
    await settleGuide(tester);
    expect(recorder.status.endReason, isNull);
    final recording = recorder.snapshot!;
    expect(recording.steps.last.page, quote);
    expect(encodeRecordingText(recording), isNot(contains(secretId)));
    expect(
      encodeGuideText(compileGuide(recording)),
      isNot(contains(secretId)),
    );
    await tester.runAsync(recorder.discard);
    await endPlayer(tester, c);
  });

  testWidgets('R11 the ring stands on the control of the open record', (
    tester,
  ) async {
    final c = await pumpPlayer(tester, pages: quotePages);
    startOn(c, quote);
    await settleGuide(tester);
    expect(keyed('guide-host-ring'), findsNothing);
    expect(find.text('Open the quote you mean.'), findsWidgets);
    expect(keyed('guide-host-not-on-screen'), findsNothing);

    // The button leads to the list; the person opens the record.
    await tester.tap(keyed('guide-host-go-to-page'));
    await settleGuide(tester);
    expect(routerOf(tester).state.uri.path, quotes);
    routerOf(tester).go(addressOf(quote));
    await settleGuide(tester);
    expect(keyed('guide-host-ring'), findsOneWidget);
    expect(find.text('Open the quote you mean.'), findsNothing);
    await endPlayer(tester, c);
  });

  testWidgets('R11 a guide that names the list still shows the control on the '
      'record opened from it', (tester) async {
    final c = await pumpPlayer(tester, pages: quotePages);
    startOn(c, quotes);
    routerOf(tester).go(addressOf(quote));
    await settleGuide(tester);
    expect(keyed('guide-host-ring'), findsOneWidget);
    await endPlayer(tester, c);
  });

  testWidgets('R11 a kind without a list is asked for without a button', (
    tester,
  ) async {
    const booking = '/organisation/:id/overview';
    final c = await pumpPlayer(tester, pages: [booking, ...quotePages]);
    startOn(c, booking);
    await settleGuide(tester);
    expect(keyed('guide-host-open-record'), findsOneWidget);
    expect(keyed('guide-host-go-to-page'), findsNothing);
    await tester.tap(keyed('guide-host-show-me'));
    await settleGuide(tester);
    expect(routerOf(tester).state.uri.path, '/members');
    await endPlayer(tester, c);
  });

  testWidgets('R12 "Show me" stays on the record the step speaks about', (
    tester,
  ) async {
    final c = await pumpPlayer(tester, pages: quotePages);
    startOn(c, quote);
    routerOf(tester).go(addressOf(quote));
    await settleGuide(tester);
    await tester.enterText(keyed(fieldKey), 'typed');
    await tester.tap(keyed('guide-host-show-me'));
    await settleGuide(tester);
    expect(routerOf(tester).state.uri.path, addressOf(quote));
    expect(find.text('typed'), findsOneWidget);
    expect(keyed('unsaved-changes-dialog'), findsNothing);
    await endPlayer(tester, c);
  });

  testWidgets('R12 the edit page of the same record opens for this record', (
    tester,
  ) async {
    final c = await pumpPlayer(tester, pages: quotePages);
    startOn(c, '$quote/edit');
    routerOf(tester).go(addressOf(quote));
    await settleGuide(tester);
    await tester.tap(keyed('guide-host-show-me'));
    await settleGuide(tester);
    expect(routerOf(tester).state.uri.path, addressOf('$quote/edit'));
    await endPlayer(tester, c);
  });

  testWidgets('R12 a page without the question today asks before typed text '
      'is lost', (tester) async {
    final c = await pumpPlayer(tester, pages: quotePages);
    startOn(c, quotes);
    await settleGuide(tester);
    await tester.enterText(keyed(fieldKey), 'typed');
    await tester.tap(keyed('guide-host-show-me'));
    await settleGuide(tester);
    expect(keyed('unsaved-changes-dialog'), findsOneWidget);
    await tester.tap(keyed('unsaved-changes-keep'));
    await settleGuide(tester);
    expect(routerOf(tester).state.uri.path, '/members');
    expect(find.text('typed'), findsOneWidget);

    await tester.tap(keyed('guide-host-show-me'));
    await settleGuide(tester);
    await tester.tap(keyed('unsaved-changes-discard'));
    await settleGuide(tester);
    expect(routerOf(tester).state.uri.path, quotes);
    expect(keyed('unsaved-changes-dialog'), findsNothing);
    await endPlayer(tester, c);
  });
}
