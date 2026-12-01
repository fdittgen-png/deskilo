// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3732 (K5) -- App availability: the receipts per compatibility number,
// the earliest floor raise or the promised channels still without a receipt,
// the receipt form (its arguments, a refusal said under its field) and a
// correction naming the receipt it corrects. On a phone and at the desk.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/core/format/date_input.dart';
import 'package:deskilo/core/i18n/format_controller.dart';
import 'package:deskilo/core/instance/app_availability.dart';
import 'package:deskilo/core/instance/app_availability_providers.dart';
import 'package:deskilo/core/instance/app_channel.dart';
import 'package:deskilo/core/instance/data/app_availability_repository.dart';
import 'package:deskilo/core/instance/data/app_availability_rows.dart';
import 'package:deskilo/core/ui/form_kit.dart';
import 'package:deskilo/features/profile/presentation/widgets/app_availability_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';

class _FakeAvailability implements AppAvailabilityRepository {
  final drafts = <AppReceiptDraft>[];
  Refusal? refusal;

  @override
  Future<AppAvailability> read() async => appAvailabilityFromJson(_answer);

  @override
  Future<AppReceiptRecorded> record(AppReceiptDraft draft) async {
    drafts.add(draft);
    final refused = refusal;
    if (refused != null) throw refused;
    return (receiptId: 'r-new', earliest: null);
  }
}

/// What app_availability_v1 answers: number 2 is on the web only, so Google
/// Play keeps it from being due; number 1 is everywhere, raised from 15 Nov.
const _answer = <String, Object?>{
  'promised': ['android_play', 'web'],
  'window_days': 30,
  'today': '2026-11-30',
  'receipts': [
    {
      'id': 'r3',
      'number': 2,
      'channel': 'web',
      'since': '2026-11-20',
      'evidence': 'https://app.example.org served commit 4f2a',
      'corrects': null,
      'recorded': '2026-11-20T10:00:00+00:00',
    },
    {
      'id': 'r2',
      'number': 1,
      'channel': 'android_play',
      'since': '2026-10-16',
      'evidence': 'Play listing 1.4.0',
      'corrects': 'r0',
      'recorded': '2026-10-17T08:00:00+00:00',
    },
    {
      'id': 'r1',
      'number': 1,
      'channel': 'web',
      'since': '2026-10-01',
      'evidence': 'release page 1.4.0',
      'corrects': null,
      'recorded': '2026-10-01T08:00:00+00:00',
    },
    {
      'id': 'r4',
      'number': 1,
      'channel': 'linux',
      'since': '2026-10-02',
      'evidence': 'a channel this app does not know',
      'corrects': null,
      'recorded': '2026-10-02T08:00:00+00:00',
    },
  ],
  'earliest': {'2': null, '1': '2026-11-15'},
};

const _phone = Size(390, 844);
const _desk = Size(1440, 900);

Future<_FakeAvailability> _pump(WidgetTester tester, Size size) async {
  final fake = _FakeAvailability();
  await pumpApp(
    tester,
    const AppAvailabilityScreen(),
    overrides: [appAvailabilityRepositoryProvider.overrideWithValue(fake)],
    size: size,
  );
  await tester.pumpAndSettle();
  return fake;
}

Future<void> _fill(
  WidgetTester tester, {
  String? number,
  AppChannel? channel,
  required String evidence,
}) async {
  if (number != null) {
    await tester.enterText(
      find.byKey(const ValueKey('app-receipt-number')),
      number,
    );
  }
  if (channel != null) {
    await tester.tap(find.byKey(const ValueKey('app-receipt-channel')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.text(channel == AppChannel.ios ? 'App Store' : 'Web app').last,
    );
    await tester.pumpAndSettle();
  }
  final since = find.byKey(const ValueKey('app-receipt-since'));
  final locale = appFormatOf(tester.element(since)).locale;
  await tester.enterText(
    find.descendant(of: since, matching: find.byType(TextField)),
    formatDateInput(DateTime(2026, 11, 28), locale: locale),
  );
  await tester.enterText(
    find.byKey(const ValueKey('app-receipt-evidence')),
    evidence,
  );
  await tester.pump();
}

Future<void> _save(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(const ValueKey('app-receipt-save')));
  await tester.tap(find.byKey(const ValueKey('app-receipt-save')));
  await tester.pumpAndSettle();
}

void main() {
  for (final (name, size) in [('phone', _phone), ('desk', _desk)]) {
    group('on a $name', () {
      testWidgets(
        'lists the numbers newest first, with their earliest raise or the channels not yet due',
        (tester) async {
          await _pump(tester, size);

          expect(
            find.text('Promised channels: Google Play, Web app'),
            findsOneWidget,
          );
          expect(find.text('Support window: 30 days'), findsOneWidget);
          expect(find.text('Not yet due: Google Play'), findsOneWidget);
          final earliest = tester
              .widget<Text>(
                find.byKey(const ValueKey('app-availability-earliest-1')),
              )
              .data!;
          expect(earliest, startsWith('Earliest floor raise: '));
          expect(earliest, contains('2026'));
          expect(
            find.byKey(const ValueKey('app-availability-due-1')),
            findsNothing,
          );
          expect(
            tester.getTopLeft(find.text('Compatibility number 2')).dy,
            lessThan(tester.getTopLeft(find.text('Compatibility number 1')).dy),
          );
          // A correction says so; a channel this app does not know keeps its word.
          expect(
            find.textContaining('Corrects an earlier receipt'),
            findsOneWidget,
          );
          await tester.scrollUntilVisible(
            find.text('Unknown channel (linux)'),
            100,
          );
          expect(find.text('Unknown channel (linux)'), findsOneWidget);
          // ... and offers no correction: the form cannot name that channel
          expect(
            find.byKey(const ValueKey('app-availability-correct-r4')),
            findsNothing,
          );
          expect(
            find.byKey(const ValueKey('app-availability-correct-r1')),
            findsOneWidget,
          );
        },
      );

      testWidgets('records a new receipt with the arguments the server takes', (
        tester,
      ) async {
        final fake = await _pump(tester, size);
        await tester.tap(find.byKey(const ValueKey('app-availability-add')));
        await tester.pumpAndSettle();

        await _fill(
          tester,
          number: '3',
          channel: AppChannel.ios,
          evidence: '  App Store listing 1.5.0 ',
        );
        await _save(tester);

        expect(fake.drafts, hasLength(1));
        expect(appReceiptRecordParams(fake.drafts.single), {
          'p_number': 3,
          'p_channel': 'ios',
          'p_since': '2026-11-28',
          'p_evidence': 'App Store listing 1.5.0',
          'p_corrects': null,
        });
        expect(find.byType(AppFormSheet), findsNothing);
      });
    });
  }

  testWidgets(
    'a receipt the server refuses for its evidence says so under the evidence',
    (tester) async {
      final fake = await _pump(tester, _phone)
        ..refusal = const Refusal(
          code: DkCode.dky03,
          message: 'the evidence is needed, at most 500 characters',
          details: '{"field": "evidence"}',
        );
      await tester.tap(find.byKey(const ValueKey('app-availability-add')));
      await tester.pumpAndSettle();

      await _fill(tester, number: '3', channel: AppChannel.web, evidence: 'x');
      await _save(tester);

      expect(fake.drafts, hasLength(1));
      expect(find.byType(AppFormSheet), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('app-receipt-evidence')),
          matching: find.text('Say what proves it, in at most 500 characters.'),
        ),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('form-sheet-error')), findsNothing);
    },
  );

  testWidgets(
    'the form refuses what the server would, before anything is sent',
    (tester) async {
      final fake = await _pump(tester, _phone);
      await tester.tap(find.byKey(const ValueKey('app-availability-add')));
      await tester.pumpAndSettle();
      await _save(tester);

      expect(fake.drafts, isEmpty);
      expect(find.text('Enter a whole number of at least 1.'), findsOneWidget);
      expect(find.text('Choose the channel.'), findsOneWidget);
    },
  );

  testWidgets(
    'a correction names the receipt it corrects, with its number and channel',
    (tester) async {
      final fake = await _pump(tester, _desk);
      await tester.tap(
        find.byKey(const ValueKey('app-availability-correct-r3')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Correct a receipt'), findsOneWidget);

      await _fill(
        tester,
        evidence: 'https://app.example.org served commit 77c1',
      );
      await _save(tester);

      expect(appReceiptRecordParams(fake.drafts.single), {
        'p_number': 2,
        'p_channel': 'web',
        'p_since': '2026-11-28',
        'p_evidence': 'https://app.example.org served commit 77c1',
        'p_corrects': 'r3',
      });
    },
  );

  test('a refusal names its field only for DKY03', () {
    expect(
      refusedReceiptField(
        const Refusal(code: DkCode.dky03, details: '{"field": "since"}'),
      ),
      AppReceiptField.since,
    );
    expect(
      refusedReceiptField(
        const Refusal(code: DkCode.dkn01, details: '{"field": "since"}'),
      ),
      isNull,
    );
    expect(
      refusedReceiptField(
        const Refusal(code: DkCode.dky03, details: 'not json'),
      ),
      isNull,
    );
  });
}
