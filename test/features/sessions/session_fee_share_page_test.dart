// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A teacher paid a share of what their classes were worth, on a phone, a tablet and a desk: the share is chosen, the statement
// shows the worth it was reckoned from, a class still to be paid waits, and a worth that changed after the confirmation is
// taken over by a person, also when it changes once more meanwhile.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/providers/purchase_providers.dart';
import 'package:deskilo/features/sessions/application/session_fee_commands.dart';
import 'package:deskilo/features/sessions/domain/session_fee_worth.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';

/// The month the statements are made for, and the one confirmed before it.
final _month = DateTime(kTestNow.year, kTestNow.month - 1);
final _before = DateTime(kTestNow.year, kTestNow.month - 2);

/// Emil's fees at 60 %, with what each class was worth ([worths], changed by a test as a refund changes it).
class _Desk {
  _Desk(this.sessions, this.worths, {FeeBasis? basis = FeeBasis.share, bool ruled = true}) {
    fees = InMemorySessionFees(
      FeeBooks(
        currency: 'EUR',
        today: () => DateTime(kTestNow.year, kTestNow.month, kTestNow.day),
        sessions: () => sessions,
        engagements: () => [_engagement],
        suppliers: () => const [FeeSupplier(id: 'sup-emil', name: 'Emil Brandt Pilates')],
        practitionerNames: const {'p-emil': 'Emil Brandt'},
        serviceNames: const {'s-mat': 'Mat Pilates'},
        bills: InMemoryFeeBills(),
        worthOf: (id) => worths[id] ?? (minor: 0, missing: const []),
      ),
      rules: [
        if (ruled)
          SessionFeeRule(
            id: 'r',
            engagementId: 'e-emil',
            practitionerId: 'p-emil',
            basis: basis,
            amountMinor: 0,
            sharePoints: 6000,
            currency: 'EUR',
            validFrom: DateTime(2025),
          ),
      ],
    );
  }

  final List<GivenSession> sessions;
  final Map<String, FeeWorth> worths;
  late final InMemorySessionFees fees;

  static final _engagement = PractitionerEngagement(
    id: 'e-emil',
    practitionerId: 'p-emil',
    kind: EngagementKind.contractor,
    validFrom: DateTime(2025),
    supplierId: 'sup-emil',
    supplierName: 'Emil Brandt Pilates',
  );
}

/// A class of Emil's on [day] of [month].
GivenSession _class(String id, DateTime month, int day) => GivenSession(
  id: id,
  practitionerId: 'p-emil',
  engagementId: 'e-emil',
  serviceId: 's-mat',
  startsAt: DateTime(month.year, month.month, day, 18),
  minutes: 60,
  booked: 10,
  attended: 10,
);

/// A class worth 129.00 that the month before was confirmed with, and one worth 100.00 this month.
Future<_Desk> _confirmedBefore() async {
  final desk = _Desk(
    [_class('old', _before, 5), _class('new', _month, 3)],
    {'old': (minor: 12900, missing: const []), 'new': (minor: 10000, missing: const [])},
  );
  final commands = SessionFeeCommands(desk.fees);
  await commands.propose('ws-1', supplierId: 'sup-emil', month: _before);
  final read = await desk.fees.statements('ws-1', supplierId: 'sup-emil');
  await commands.confirm('ws-1', read.statements.single);
  return desk;
}

const _changed = 'fee-worth-fee-line-old-p-emil';
const _take = 'fee-worth-take-fee-line-old-p-emil';

Finder _key(String k) => find.byKey(ValueKey(k));

/// The widget [key] with [text] in it.
Finder _says(String key, String text) =>
    find.descendant(of: _key(key), matching: find.textContaining(text), matchRoot: true);

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key));
  await tester.pumpAndSettle();
  await tester.tap(_key(key));
  await tester.pumpAndSettle();
}

/// The field [key] holds the text.
String _typed(WidgetTester tester, String key) =>
    tester.widget<EditableText>(find.descendant(of: _key(key), matching: find.byType(EditableText))).controller.text;

Future<void> _type(WidgetTester tester, String key, String text) async {
  await tester.enterText(find.descendant(of: _key(key), matching: find.byType(EditableText)), text);
  await tester.pumpAndSettle();
}

/// Opens [to] at [width] with [desk]'s fees.
Future<void> _pump(
  WidgetTester tester,
  double width,
  _Desk desk, {
  String to = '/money/fee-statements/sup-emil',
}) async {
  tester.view.physicalSize = Size(width, 960);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(
          sessionResources: InMemorySessionResources(
            offered: (_, _) async => false,
            practitioners: const {
              'ws-1': [SessionPractitioner(id: 'p-emil', displayName: 'Emil Brandt')],
            },
            engagements: InMemoryPractitionerEngagements(
              engagements: {
                'ws-1': [_Desk._engagement],
              },
            ),
          ),
        ),
        sessionFeePortProvider.overrideWithValue(desk.fees),
        feeMakesBillProvider.overrideWith((ref, _) async => true),
        purchasesProvider.overrideWith((ref, _) async => const <PurchaseSummary>[]),
        enabledFeaturesSyncProvider.overrideWithValue({
          for (final f in WorkspaceFeature.values)
            if (f != WorkspaceFeature.recordingPrivacy) f,
        }),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  unawaited(GoRouter.of(tester.element(find.byType(Scaffold).first)).push(to));
  await tester.pumpAndSettle();
}

void main() {
  for (final width in const [390.0, 768.0, 1440.0]) {
    testWidgets('the share is chosen, says what the teacher reads, and is on the statement ($width)', (tester) async {
      final desk = _Desk(
        [_class('a', _month, 3)],
        {
          'a': (minor: 14900, missing: const [FeeWorthGap.membership]),
        },
        ruled: false,
      );
      await _pump(tester, width, desk);
      await _tap(tester, 'fee-propose');
      await _tap(tester, 'fee-settle-a-rule');
      expect(_key('fee-rule-share-read'), findsNothing);
      await _tap(tester, 'fee-rule-basis-hour');
      expect(_key('fee-rule-share-read'), findsNothing);
      await _tap(tester, 'fee-rule-basis-share');
      expect(
        _says('fee-rule-share-read', 'The teacher sees on their statement what each of these classes was worth.'),
        findsOneWidget,
      );
      expect(_key('fee-rule-amount'), findsNothing);
      expect(_says('fee-rule-share', 'VAT included'), findsWidgets);
      // refused by the sheet first, then sent
      await _type(tester, 'fee-rule-share', '101');
      await _tap(tester, 'fee-rule-save');
      expect(find.textContaining('from 0 to 100'), findsOneWidget);
      await _type(tester, 'fee-rule-share', '33.33');
      await _tap(tester, 'fee-rule-save');
      expect(_says('fee-line-fee-line-a-p-emil', '33.33% of €149.00, VAT included'), findsOneWidget);
      expect(_says('fee-line-fee-line-a-p-emil', 'Not in it: visits by membership'), findsOneWidget);
      expect(_says('fee-total', '49.66'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a changed worth stands on the open statement and is taken over by a person ($width)', (tester) async {
      final desk = await _confirmedBefore();
      desk.worths['old'] = (minor: 10900, missing: const []);
      await _pump(tester, width, desk);
      await _tap(tester, 'fee-propose');
      expect(_says('fee-total', '60.00'), findsOneWidget);
      for (final amount in ['129.00', '109.00', '77.40', '65.40']) {
        expect(_says(_changed, amount), findsOneWidget);
      }
      await _tap(tester, _take);
      expect(_typed(tester, 'fee-correct-amount'), '65.40');
      expect(_typed(tester, 'fee-correct-label'), contains('109.00'));
      await _tap(tester, 'fee-correct-save');
      expect(_key('fee-correct-save'), findsNothing);
      expect(_says('fee-total', '48.00'), findsOneWidget);
      expect(_key('fee-worth-changed'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a worth that changed again under the sheet is shown there, and saving then takes it over', (tester) async {
    final desk = await _confirmedBefore();
    desk.worths['old'] = (minor: 10900, missing: const []);
    await _pump(tester, 390, desk);
    await _tap(tester, 'fee-propose');
    await _tap(tester, _take);
    desk.worths['old'] = (minor: 8900, missing: const []);
    await _tap(tester, 'fee-correct-save');
    expect(find.text('The statement changed. Look at it, then try again.'), findsOneWidget);
    expect(_says('fee-correct-worth', '89.00'), findsOneWidget);
    expect(_typed(tester, 'fee-correct-amount'), '53.40');
    expect(_typed(tester, 'fee-correct-label'), contains('89.00'));
    await _tap(tester, 'fee-correct-save');
    expect(_key('fee-correct-save'), findsNothing);
    expect(_says('fee-total', '36.00'), findsOneWidget);
  });

  testWidgets('a worth given back under the sheet needs no correction, and the sheet says so', (tester) async {
    final desk = await _confirmedBefore();
    desk.worths['old'] = (minor: 10900, missing: const []);
    await _pump(tester, 390, desk);
    await _tap(tester, 'fee-propose');
    await _tap(tester, _take);
    desk.worths['old'] = (minor: 12900, missing: const []);
    await _tap(tester, 'fee-correct-save');
    await _tap(tester, 'fee-correct-save');
    expect(find.text('This class no longer needs a correction.'), findsOneWidget);
    expect(_says('fee-total', '60.00'), findsOneWidget);
  });

  testWidgets('a class somebody has still to pay waits, and is left open', (tester) async {
    final desk = _Desk(
      [_class('a', _month, 3), _class('b', _month, 4)],
      {'a': (minor: 10000, missing: const []), 'b': (minor: 5000, missing: const [FeeWorthGap.toPay])},
    );
    await _pump(tester, 390, desk);
    await _tap(tester, 'fee-propose');
    expect(find.text('What it was worth is not known yet: places still to be paid.'), findsOneWidget);
    expect(_key('fee-settle-b-roster'), findsOneWidget);
    expect(_says('fee-total', '60.00'), findsOneWidget);
    await _tap(tester, 'fee-confirm');
    expect(find.textContaining('1 session stays open'), findsOneWidget);
  });

  testWidgets('a rule of a kind this app does not know is shown and not opened', (tester) async {
    final desk = _Desk(const [], const {}, basis: null);
    await _pump(tester, 390, desk, to: '/sessions/practitioners');
    await tester.tap(find.text('Emil Brandt').first);
    await tester.pumpAndSettle();
    expect(_key('fee-rule-r'), findsOneWidget);
    expect(tester.widget<IconButton>(_key('fee-rule-open-r')).onPressed, isNull);
  });
}
