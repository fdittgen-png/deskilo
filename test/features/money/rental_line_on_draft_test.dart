// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A draft invoice that bills a rental: its line is read and never edited, it can be taken off, and it leaves with its
// customer.
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_rentals.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/seed/demo_space_seed.dart';
import 'package:deskilo/core/time/business_day_providers.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/space_rental.dart';
import 'package:deskilo/features/money/domain/standalone_invoice.dart';
import 'package:deskilo/features/money/presentation/standalone/standalone_invoice_screen.dart';
import 'package:deskilo/features/money/presentation/standalone/standalone_missing_text.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/rental_charge_providers.dart';
import 'package:deskilo/features/money/providers/standalone_invoice_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';

const _customer = 'demo-customer-lumi';

/// Lets the page's reads and transitions finish.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 16; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Finder _key(String k) => find.byKey(ValueKey(k));

/// The words of the text under the key [k].
String _words(WidgetTester tester, String k) => tester.widget<Text>(_key(k)).data!;

/// Opens a saved draft of the Demo's customer that bills a rental of the studio, and answers its container. [invoiced]
/// issues another invoice of the same rental after the draft was saved; [wrong] puts four lines on the draft: a rental of
/// nobody, a cancelled one, and the good one twice. [mayOpen] is the person's right to open the invoice.
Future<ProviderContainer> _open(
  WidgetTester tester, {
  double width = 1440,
  Locale locale = const Locale('en'),
  bool invoiced = false,
  bool wrong = false,
  bool? mayOpen,
}) async {
  tester.view.physicalSize = Size(width, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final f = DemoFixture.build();
  final space = DemoSpaceKey.home.id;
  late ProviderContainer container;
  late StandaloneSaved saved;
  late List<Map<String, Object?>> lines;
  await tester.runAsync(() async {
    container = ProviderContainer(overrides: [
      ...demoOverrides(f),
      dayBoundarySchedulerProvider.overrideWithValue(const PinnedDayBoundaries()),
      if (mayOpen != null) mayOpenCustomerInvoiceProvider.overrideWithValue(mayOpen),
    ])..listen(currentWorkspaceProvider, (_, _) {});
    await container.read(currentWorkspaceProvider.future);
    await container.read(billingCustomerRepositoryProvider).create(
      space,
      const BillingPartyDraft(company: 'Atelier Plume', street: '4 rue des Lilas', postalCode: '34000', city: 'Montpellier', countryCode: 'FR'),
      requestId: 'plume',
    );
    final rentals = demoSpaceRentals(f, DemoSpaceKey.home);
    for (var i = 0; i < 20 && rentals.rentals.length < 4; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    final day = DateTime.utc(f.seededAt.year + 1, 6, 2);
    /// Rents the studio for two hours from [hour] and answers the booking and its charge.
    Future<({String booking, String charge})> rent(int hour) async {
      final rented = await rentals.rent(space, (
        requestId: 'draft-$hour', customerId: _customer, place: (kind: RentalPlaceKind.office, id: DemoSpace.studio),
        startsAt: day.add(Duration(hours: hour)), endsAt: day.add(Duration(hours: hour + 2)), unit: PriceUnit.hour, units: null,
      ));
      final open = await demoRentalCharges(f, DemoSpaceKey.home).toInvoice(space);
      return (booking: rented.reservationId, charge: open.firstWhere((c) => c.reservationId == rented.reservationId).chargeId);
    }

    final charge = (await rent(8)).charge;
    final commands = container.read(standaloneInvoiceCommandsProvider);
    final draft = StandaloneDraft(
      subjectMemberId: _customer, serviceDate: day, dueOn: day,
      lines: [
        StandaloneLine(
          description: '', quantity: '', unitCode: '', unitLabel: '', unitPrice: '', reservationChargeId: charge,
        ),
      ],
    );
    saved = await commands.saveDraft(workspaceId: space, draft: draft);
    // as the server answers it: the wire of a save names the charge, the answer adds the facts
    final line = {...saved.lines.single.toWire(), 'text': saved.lines.single.textFacts};
    lines = [line];
    if (wrong) {
      final gone = await rent(12);
      await f.spaceReservations.at(DemoSpaceKey.home).cancel(gone.booking);
      lines = [
        {...line, 'line_id': null, 'reservation_charge_id': 'nobody'},
        {...line, 'line_id': null, 'reservation_charge_id': gone.charge},
        line,
        {...line, 'line_id': null},
      ];
    }
    if (invoiced) {
      final other = await commands.saveDraft(workspaceId: space, draft: draft);
      await commands.issue(workspaceId: space, draftId: other.draftId, revision: other.revision, requestId: 'other');
    }
    await container.read(workspaceMembersProvider.future);
    await container.read(memberNamesProvider.future);
  });
  addTearDown(container.dispose);
  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: MaterialApp.router(
      routerConfig: GoRouter(routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => StandaloneInvoiceScreen(projectDraft: {
            'draft_id': saved.draftId, 'revision': saved.revision, 'customer': _customer,
            'day': '2027-06-02', 'due': '2027-07-02', 'reference': '', 'order': '',
            'lines': lines,
          }),
        ),
        GoRoute(path: '/invoices/:id', builder: (_, _) => const Text('the invoice', key: ValueKey('the-invoice'))),
      ]),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: locale,
    ),
  ));
  await _settle(tester);
  return container;
}

void main() {
  for (final width in const [390.0, 1440.0]) {
    testWidgets('the line of a rental is read without fields at $width px', (tester) async {
      await _open(tester, width: width);
      expect(_words(tester, 'rental-line-0-text'), contains('10:00'));
      expect(_words(tester, 'rental-line-0-price'), startsWith('2 hours × '));
      expect(_words(tester, 'rental-line-0-price'), contains('35'));
      expect(_key('standalone-line-0-description'), findsNothing);
      expect(_key('standalone-line-0-price'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  for (final width in const [390.0, 1440.0]) {
    testWidgets('a rental that is on an invoice since names it, and leads there, at $width px', (tester) async {
      await _open(tester, width: width, invoiced: true);
      await tester.tap(_key('standalone-check'));
      await _settle(tester);
      final said = find.descendant(of: _key('standalone-rental-invoiced'), matching: find.byType(Text));
      expect(tester.widget<Text>(said.first).data, matches(RegExp(r'^.+ of 2 Jun \d{4} is on invoice .+\.$')));
      expect(find.textContaining('rental_invoiced'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.tap(_key('inline-banner-action'));
      await _settle(tester);
      expect(_key('the-invoice'), findsOneWidget);
    });
  }

  testWidgets('whoever may not open the invoice reads which it is, without a button', (tester) async {
    await _open(tester, invoiced: true, mayOpen: false);
    await tester.tap(_key('standalone-check'));
    await _settle(tester);
    expect(_key('standalone-rental-invoiced'), findsOneWidget);
    expect(_key('inline-banner-action'), findsNothing);
  });

  testWidgets('the screen says what is wrong with each line of a rental', (tester) async {
    await _open(tester, width: 390, wrong: true);
    // tall enough for the four lines and the buttons under them
    tester.view.physicalSize = const Size(390, 4000);
    await _settle(tester);
    await tester.tap(_key('standalone-check'));
    await _settle(tester);
    for (final said in const ['Line 1: this rental is not', 'Line 2: this rental was cancelled', 'Line 4: this rental is on another line']) {
      expect(find.descendant(of: _key('standalone-missing'), matching: find.textContaining(said)), findsOneWidget, reason: said);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('it reads in the language of the person', (tester) async {
    await _open(tester, locale: const Locale('de'));
    expect(_words(tester, 'rental-line-0-price'), startsWith('2 Stunden × '));
  });

  testWidgets('taking it off leaves an empty line to write in', (tester) async {
    await _open(tester);
    await tester.tap(_key('rental-line-0-remove'));
    await _settle(tester);
    expect(_key('rental-line-0-text'), findsNothing);
    expect(_key('standalone-line-0-description'), findsOneWidget);
    expect(_key('rentals-taken-off'), findsNothing);
  });

  testWidgets('another customer takes it off, and the person is told', (tester) async {
    await _open(tester);
    await tester.tap(_key('standalone-customer'));
    await _settle(tester);
    await tester.enterText(_key('customer-pick-search'), 'plume');
    await _settle(tester);
    await tester.tap(find.textContaining('Atelier Plume').last);
    await _settle(tester);
    expect(_key('rental-line-0-text'), findsNothing);
    expect(find.descendant(of: _key('rentals-taken-off'), matching: find.textContaining('previous customer')), findsOneWidget);
  });

  test('what is wrong with the line of a rental says what to do', () {
    final said = standaloneMissingSentence(
      AppLocalizationsEn(), const ['line_1_rental', 'line_2_rental_cancelled', 'line_3_rental_twice'],
    );
    expect(said, allOf(contains('Line 1: this rental is not'), contains('Line 2: this rental was cancelled'), contains('Line 3: this rental is on another line')));
  });
}
