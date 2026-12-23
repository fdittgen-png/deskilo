// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A closed period that keeps another amount received than its payments come to: the check of the period counts it, names
// the invoice and both amounts, says what a person can do, and the hand-over asks before the files go out.
import 'package:deskilo/features/money/domain/period_check.dart';
import 'package:deskilo/features/money/domain/period_check_handover.dart';
import 'package:deskilo/features/money/presentation/widgets/period_check_result.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';
import 'period_check_answers.dart';

/// One receipt of a closed November: [booked] in the books, [paid] by the payments.
Map<String, Object?> _closed({int booked = 10000, int? paid = 6000}) => {
  'document_id': 'i7',
  'number': 'F-7',
  'currency': 'EUR',
  'day': '2026-05-15',
  'period_from': '2026-05-01',
  'period_to': '2026-05-31',
  'booked_cents': booked,
  'paid_cents': ?paid,
  'difference_cents': booked - (paid ?? 0),
};

/// The answer whose entries are clean and list [receipts] of closed periods.
PeriodCheck _check(List<Map<String, Object?>> receipts, {String? state}) =>
    PeriodCheck.fromJson(
      periodAnswer(
        state: state,
        postings: cleanPart({'closed_receipts': receipts}),
      ),
    );

void main() {
  test(
    'the check has differences although the server calls the part clean',
    () {
      final check = _check([_closed()]);
      expect(check.verdict, PeriodCheckVerdict.differences);
      final part = check.section(PeriodCheckPart.postings);
      expect(part.state, PeriodCheckState.differences);
      final line = part.differences.single;
      expect(line.reason, PeriodCheckReason.closedReceipt);
      expect(
        (line.number, line.documentId, line.amountCents),
        ('F-7', 'i7', 4000),
      );
      expect(line.closed!.bookedCents, 10000);
      expect(line.closed!.paidCents, 6000);
    },
  );

  test('no list, or an empty one, leaves the check clean', () {
    expect(
      PeriodCheck.fromJson(periodAnswer()).verdict,
      PeriodCheckVerdict.clean,
    );
    expect(_check(const []).verdict, PeriodCheckVerdict.clean);
  });

  test('a line without one of its amounts is not checked, never clean', () {
    expect(
      _check([_closed(paid: null)]).verdict,
      PeriodCheckVerdict.notChecked,
    );
  });

  test('the hand-over asks to accept it, and its file says so', () {
    final handover = HandoverCheck(_check([_closed()]));
    expect(handover.ask, HandoverCheckAsk.acceptDifferences);
    final written = periodCheckFile(
      handover,
      sentWithDifferences: true,
      sentWithoutCompleteCheck: false,
    );
    expect(written, contains('"result": "differences"'));
    expect(written, contains('"booked_cents": 10000'));
  });

  for (final (booked, paid, text, help) in [
    (10000, 6000, ['€100.00', '€60.00'], '€40.00'),
    (3000, 10000, ['€30.00', '€100.00'], '€70.00'),
  ]) {
    testWidgets('the page names invoice and amounts: $booked for $paid', (
      tester,
    ) async {
      final opened = <String>[];
      await pumpApp(
        tester,
        Scaffold(
          body: SingleChildScrollView(
            child: PeriodCheckResult(
              check: _check([_closed(booked: booked, paid: paid)]),
              onOpen: opened.add,
            ),
          ),
        ),
        size: const Size(390, 2400),
        locale: const Locale('en'),
      );
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('period-check-verdict')))
            .data,
        contains('1'),
      );
      final line = find.textContaining('F-7: the closed period');
      expect(line, findsOneWidget);
      for (final amount in text) {
        expect(find.textContaining(amount), findsWidgets);
      }
      // the difference is said without its sign: both amounts stand above it
      final what = tester
          .widget<Text>(find.textContaining('Reopen that period'))
          .data!;
      expect(what, contains(help));
      expect(what, isNot(contains('-')));
      await tester.tap(line);
      expect(opened, ['/invoices/i7']);
    });
  }
}
