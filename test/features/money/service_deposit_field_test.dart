// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3637 -- an appointment's deposit on the service sheet: its share of the price, empty following the business; where
// the business's country invoices no deposit the field takes none and says why; a share above the whole price is
// said under the field. Saved with the other appointment times, a one-field change keeps the rest.
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/money/presentation/widgets/service_session_fields.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

Future<ServiceSessionDraft> _pump(WidgetTester tester, {String? unavailableIn, int? percent}) async {
  final draft = ServiceSessionDraft(ServiceSessionFacts(
    offeredAs: ServiceOffer.appointment,
    delivery: ServiceDelivery.onSite,
    appointment: AppointmentTimes(bufferAfter: 15, depositPercent: percent),
  ));
  addTearDown(draft.dispose);
  await tester.pumpWidget(ProviderScope(child: MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: SingleChildScrollView(
        child: ServiceSessionFields(
          draft: draft,
          workspaceId: 'ws-1',
          appointmentTimes: true,
          depositUnavailableIn: unavailableIn,
        ),
      ),
    ),
  )));
  await tester.pumpAndSettle();
  return draft;
}

TextField _field(WidgetTester tester) => tester.widget<TextField>(
    find.descendant(of: find.byKey(const ValueKey('services-deposit-percent')), matching: find.byType(TextField)));

void main() {
  testWidgets('the share is the service\'s own, and a one-field change keeps the other times', (tester) async {
    final draft = await _pump(tester, percent: 25);
    expect(_field(tester).enabled, isTrue);
    expect(find.text('Empty follows the business\'s setting; 0 asks none'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('services-deposit-percent')), '30');
    expect(draft.facts.appointment, const AppointmentTimes(bufferAfter: 15, depositPercent: 30));
    expect(draft.facts.appointment.toRow()['session_deposit_percent'], 30);
  });

  testWidgets('where the country invoices no deposit, the field takes none and says why', (tester) async {
    await _pump(tester, unavailableIn: 'Germany');
    expect(_field(tester).enabled, isFalse);
    expect(find.textContaining('No deposit is invoiced in Germany yet'), findsOneWidget);
  });

  testWidgets('a share above the whole price is said under the field and is not valid', (tester) async {
    final draft = await _pump(tester);
    await tester.enterText(find.byKey(const ValueKey('services-deposit-percent')), '150');
    await tester.pumpAndSettle();
    expect(find.textContaining('A deposit is at most 100'), findsOneWidget);
    expect(draft.facts.appointment.valid, isFalse);
  });
}
