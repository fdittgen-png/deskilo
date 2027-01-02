// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3637 -- booking an appointment that asks a deposit: the person is told the time is held until when, what to pay and
// on which invoice, with Pay opening their finances; a booking refused because the person holds as many unpaid
// deposits as the business allows says how many; one where no deposit is invoiced says so.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/account_activity_repository.dart';
import 'package:deskilo/features/money/domain/finance_overview.dart';
import 'package:deskilo/features/money/presentation/screens/my_finances_screen.dart';
import 'package:deskilo/features/money/presentation/widgets/finance_invoice_peek.dart';
import 'package:deskilo/features/money/providers/finance_overview_provider.dart';
import 'package:deskilo/features/sessions/domain/appointments.dart';
import 'package:deskilo/features/sessions/domain/session_booking.dart';
import 'package:deskilo/features/sessions/providers/session_booking_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/mock_providers.dart';

final _start = kTestNow.add(const Duration(days: 1)).toUtc();

class _Port implements AppointmentPort {
  _Port({this.refusal, this.code = DkCode.dko08});

  /// The detail the booking is refused with; null books it, held for its deposit.
  final String? refusal;

  /// The code of that refusal.
  final String code;

  @override
  Future<List<AppointmentService>> services(String workspaceId) async => const [
    AppointmentService(id: 'svc-massage', name: 'Massage', durationMinutes: 60),
  ];

  @override
  Future<List<FreeTime>> freeTimes(String workspaceId, {required String serviceId, String? practitionerId,
      required DateTime day}) async =>
      [FreeTime(practitionerId: 'p-lea', startsAt: _start, endsAt: _start.add(const Duration(hours: 1)))];

  @override
  Future<AppointmentAnswer> book(String workspaceId, {required String requestId, required String serviceId,
      String? practitionerId, required DateTime startsAt, required String memberId}) async {
    if (refusal case final detail?) {
      throw PostgrestException(message: 'refused', code: code, details: detail);
    }
    return AppointmentAnswer(
      booking: SessionBookingAnswer(
        bookingId: 'b-1',
        state: SessionBookingState.held,
        heldUntil: kTestNow.add(const Duration(minutes: 30)),
        deposit: const DepositDue(invoiceId: 'i-1', number: 'F-ACPT-7', amountMinor: 1500, currency: 'EUR'),
      ),
      sessionId: 's-1',
      practitionerId: 'p-lea',
      startsAt: startsAt,
      endsAt: startsAt.add(const Duration(hours: 1)),
    );
  }

  @override
  Future<AppointmentAnswer> reschedule(String workspaceId, {required String requestId, required String bookingId,
      String? practitionerId, required DateTime startsAt}) => throw UnimplementedError('this page books, it moves nothing');
}

Future<void> _book(WidgetTester tester, _Port port, {FakeAccountActivityRepository? finances}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(accountActivity: finances),
        enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet()),
        appointmentPortProvider.overrideWithValue(port),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  unawaited(GoRouter.of(tester.element(find.byType(Scaffold).first)).push('/sessions/book'));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('appointment-open')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('appointment-day-1')));
  await tester.pumpAndSettle();
  await tester.tap(find.byWidgetPredicate(
      (w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('appointment-time-')).first);
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.byKey(const ValueKey('appointment-confirm')));
  await tester.tap(find.byKey(const ValueKey('appointment-confirm')));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  testWidgets('a held appointment says until when, what to pay and on which invoice, and offers to pay', (tester) async {
    await _book(tester, _Port());
    expect(find.textContaining('F-ACPT-7'), findsOneWidget);
    expect(find.textContaining('15'), findsWidgets);
    expect(find.byKey(const ValueKey('appointment-pay-deposit')), findsOneWidget);
  });

  testWidgets('paying the deposit opens that invoice, with the id of the server in front of the business\'s own',
      (tester) async {
    final finances = FakeAccountActivityRepository();
    await _book(tester, _Port(), finances: finances);
    final here = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first)).read(financeCurrentTargetProvider)!;
    expect(here.financeKey, isNot(here.workspaceId));
    // made by the booking: what my finances read before it does not hold it
    finances.financeOverview = FinanceOverview(invoices: [
      FinanceInvoice(
        id: 'i-1', workspaceId: here.workspaceId, workspaceName: 'Studio', number: 'F-ACPT-7',
        issuedAt: kTestNow, totalCents: 1500, paidCents: 0, currency: 'EUR', state: FinanceState.open,
      ).onInstallation(here.installationId),
    ]);
    // the notice has come up to its place
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.byKey(const ValueKey('appointment-pay-deposit')));
    await tester.pumpAndSettle();
    final peek = tester.widget<FinanceInvoicePeek>(find.byType(FinanceInvoicePeek));
    expect(peek.invoice.number, 'F-ACPT-7');
    expect(tester.widget<MyFinancesScreen>(find.byType(MyFinancesScreen)).workspaceId, here.financeKey);
  });

  testWidgets('a person at the business\'s limit of unpaid deposits is told the limit', (tester) async {
    await _book(tester, _Port(refusal: '{"reason": "deposit_pending", "max": 2}'));
    expect(find.textContaining('2 appointments'), findsOneWidget);
  });

  testWidgets('a deposit whose invoice cannot be issued says what it lacks', (tester) async {
    await _book(tester, _Port(code: DkCode.dki01, refusal: 'vat_charged_not_registered,line_1_vat_charged:20'));
    expect(find.textContaining('does not charge VAT'), findsOneWidget);
    expect(find.textContaining('line 1 was recorded with 20'), findsOneWidget);
  });

  testWidgets('where no deposit is invoiced, the refusal says so', (tester) async {
    await _book(tester, _Port(refusal: '{"reason": "deposit_unsupported", "missing": "country"}'));
    expect(find.textContaining('no deposit can be invoiced here'), findsOneWidget);
  });
}
