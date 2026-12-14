// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4932 -- the till's commissioning in its readiness: what is missing, for the business and for each till; the owner
// grants an exemption (its basis and expiry required, refused in the sheet without them) and reopens selling past a
// German TSE outage's cutoff with a reason; a cashier reads the state and the dates, with no button and no basis.
// At 390 and 1440.
import 'package:deskilo/core/demo/data/till/demo_till_commissioning.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/money/domain/counter_till.dart';
import 'package:deskilo/features/money/presentation/till_commissioning_panel.dart';
import 'package:deskilo/features/money/providers/till_drawer_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();

TillReadiness _readiness({
  required bool owner,
  bool blocked = true,
  String state = 'not_commissioned',
}) => TillReadiness.fromJson({
  'country': 'DE',
  'fiscal_obligation': 'register_required',
  'ready': false,
  'operations': const <Object?>[],
  'commissioning': {
    'state': state,
    if (state == 'exempt') 'exempt_until': '2026-12-20T00:00:00Z',
    if (state == 'exempt' && owner) 'exemption_basis': 'audit booked',
    'missing': [
      {'kind': 'tse_connection', 'scope': 'business', 'reason': 'tse_test'},
    ],
    'kinds': [
      {'kind': 'tse_certification', 'scope': 'business', 'binds': 'tse'},
    ],
  },
  'tills': [
    {
      'till_id': 't-1',
      'name': 'Kasse 1',
      'state': 'not_commissioned',
      'missing': [
        {
          'kind': 'tse_client',
          'scope': 'till',
          'reason': 'tse_client_missing',
          'till_id': 't-1',
        },
      ],
    },
  ],
  'outages': [
    {
      'outage_id': 'o-1',
      'till_id': 't-1',
      'started_at': '2026-12-10T08:00:00Z',
      'cutoff_at': '2026-12-12T08:00:00Z',
      'blocked': blocked,
    },
  ],
  'owner': owner,
  'details': owner,
  'operations_ready': true,
  'mode': 'warn',
});

Future<DemoTillCommissioning> _pump(
  WidgetTester tester,
  TillReadiness readiness,
  Size size,
) async {
  final port = DemoTillCommissioning();
  await pumpApp(
    tester,
    Scaffold(
      body: SingleChildScrollView(
        child: TillCommissioningPanel(
          workspaceId: 'ws-1',
          readiness: readiness,
        ),
      ),
    ),
    size: size,
    overrides: [
      ...standardTestOverrides(clock: FixedClock(DateTime(2026, 12, 14, 9))),
      tillCommissioningPortProvider.overrideWithValue(port),
    ],
  );
  return port;
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    group('at ${size.width.toInt()}', () {
      testWidgets(
        'what is missing, for the business and for each till, and the outage past its cutoff',
        (tester) async {
          await _pump(tester, _readiness(owner: true), size);
          expect(
            find.byKey(
              const ValueKey('till-commissioning-state-not_commissioned'),
            ),
            findsOneWidget,
          );
          expect(
            find.text(
              _en.tillCommissioningGap(
                _en.tillEvidenceTseConnection,
                _en.tillGapTseTest,
              ),
            ),
            findsOneWidget,
          );
          expect(find.text('Kasse 1'), findsOneWidget);
          expect(
            find.byKey(const ValueKey('till-commissioning-gap-t-1-tse_client')),
            findsOneWidget,
          );
          expect(find.textContaining('Kasse 1: '), findsOneWidget);
          expect(
            find.byKey(const ValueKey('till-outage-reopen-o-1')),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull);
        },
      );

      testWidgets(
        'the owner grants an exemption: its basis and expiry required',
        (tester) async {
          final port = await _pump(tester, _readiness(owner: true), size);
          await _tap(
            tester,
            find.byKey(const ValueKey('till-commissioning-exempt')),
          );
          await _tap(
            tester,
            find.byKey(const ValueKey('till-exemption-submit')),
          );
          expect(find.text(_en.tillExemptionBasisMissing), findsOneWidget);
          expect(port.records, isEmpty);

          await tester.enterText(
            find.descendant(
              of: find.byKey(const ValueKey('till-exemption-basis')),
              matching: find.byType(EditableText),
            ),
            'audit booked',
          );
          await tester.enterText(
            find.descendant(
              of: find.byKey(const ValueKey('till-exemption-expiry')),
              matching: find.byType(EditableText),
            ),
            '12/31/2026',
          );
          await tester.pumpAndSettle();
          await _tap(
            tester,
            find.byKey(const ValueKey('till-exemption-submit')),
          );
          expect(port.records.single['basis'], 'audit booked');
          expect(port.records.single['expires_at'], DateTime(2027));
        },
      );

      testWidgets('the owner reopens selling with a reason', (tester) async {
        final port = await _pump(tester, _readiness(owner: true), size);
        await _tap(
          tester,
          find.byKey(const ValueKey('till-outage-reopen-o-1')),
        );
        await _tap(tester, find.byKey(const ValueKey('till-reopen-submit')));
        expect(find.text(_en.tillOutageReopenReasonMissing), findsOneWidget);
        await tester.enterText(
          find.descendant(
            of: find.byKey(const ValueKey('till-reopen-reason')),
            matching: find.byType(EditableText),
          ),
          'provider incident',
        );
        await _tap(tester, find.byKey(const ValueKey('till-reopen-submit')));
        expect(port.records.single, {
          'kind': 'reopening',
          'outage_id': 'o-1',
          'reason': 'provider incident',
        });
      });

      testWidgets(
        'the owner switches the mode: the form offers each by name and sends it',
        (tester) async {
          final port = await _pump(tester, _readiness(owner: true), size);
          expect(
            find.byKey(const ValueKey('till-commissioning-mode-warn')),
            findsOneWidget,
          );
          await _tap(
            tester,
            find.byKey(const ValueKey('till-commissioning-mode')),
          );
          await _tap(tester, find.byKey(const ValueKey('till-mode-field')));
          await _tap(
            tester,
            find.byKey(const ValueKey('till-mode-enforce')).last,
          );
          await _tap(tester, find.byKey(const ValueKey('till-mode-submit')));
          expect(port.records.single['kind'], 'mode');
          expect(port.records.single['mode'], 'enforce');
        },
      );

      testWidgets(
        'while it only warns, the till sells under a notice of what is missing',
        (tester) async {
          final readiness = _readiness(owner: false);
          expect(readiness.sells, isTrue);
          await pumpApp(
            tester,
            Scaffold(
              body: TillUncommissionedNotice(
                readiness: readiness,
                child: const Text('the till'),
              ),
            ),
            size: size,
            overrides: standardTestOverrides(),
          );
          expect(find.text('the till'), findsOneWidget);
          expect(
            find.text(
              _en.tillUncommissionedNotice(
                '${_en.tillEvidenceTseConnection}, ${_en.tillEvidenceTseClient}',
              ),
            ),
            findsOneWidget,
          );
        },
      );

      testWidgets(
        'a cashier reads the state and its date: no action, no basis',
        (tester) async {
          await _pump(tester, _readiness(owner: false, state: 'exempt'), size);
          expect(
            find.byKey(const ValueKey('till-commissioning-exempt')),
            findsNothing,
          );
          expect(
            find.byKey(const ValueKey('till-commissioning-record')),
            findsNothing,
          );
          expect(
            find.byKey(const ValueKey('till-outage-reopen-o-1')),
            findsNothing,
          );
          expect(find.textContaining('audit booked'), findsNothing);
          expect(
            find.textContaining(_en.tillCommissioningExempt('').trim()),
            findsOneWidget,
          );
        },
      );
    });
  }
}
