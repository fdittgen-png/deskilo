// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690 step 5 -- renting out a space: an office's prices set as a task; "Rent out" names a billing customer, shows the
// place's prices and rents it, the customer charged the cheapest total; a rental's refusals are said in their words;
// the button is offered only with the rental and the billing customers on, to who manages billing.
import 'package:deskilo/app/space_rental/space_rental_screen.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/demo/data/space_rental_repository.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/space_rental.dart';
import 'package:deskilo/features/money/presentation/rental/rental_words.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/space_rental_providers.dart';
import 'package:deskilo/features/reservations/presentation/widgets/space_rent_out.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';

final _en = AppLocalizationsEn();
const _lumi = BillingParty(subjectId: 'c-1', revision: 1, draft: BillingPartyDraft(company: 'Atelier Lumi'));
const _gone = BillingParty(subjectId: 'c-2', revision: 1, draft: BillingPartyDraft(company: 'Old Tenant'), archived: true);

Finder _key(String k) => find.byKey(ValueKey(k));

Future<void> _frames(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pump(const Duration(milliseconds: 300));
}

/// A page with one button that opens [open]; the providers of the rental around it.
Future<FakeSpaceRentalRepository> _pump(
  WidgetTester tester,
  Future<Object?> Function(BuildContext context) open, {
  Set<WorkspaceFeature> features = const {WorkspaceFeature.spaceRental, WorkspaceFeature.billingCustomers},
  Set<WorkspacePermission> rights = const {WorkspacePermission.manageBilling},
  Widget? child,
}) async {
  final rentals = FakeSpaceRentalRepository();
  await rentals.setFees('ws-1', officeId: 'o-1', fees: [
    (unit: RoomFeeUnit.hour, feeCents: 3000),
    (unit: RoomFeeUnit.day, feeCents: 15000),
  ]);
  tester.view.physicalSize = const Size(1440, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(),
        spaceRentalRepositoryProvider.overrideWithValue(rentals),
        billingCustomersProvider.overrideWith((ref, _) async => const [_lumi, _gone]),
        enabledFeaturesSyncProvider.overrideWithValue(features),
        myPermissionsProvider.overrideWithValue(rights),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Scaffold(
          body: Builder(
            builder: (context) => Column(
              children: [
                FilledButton(key: const ValueKey('open'), onPressed: () => open(context), child: const Text('open')),
                ?child,
              ],
            ),
          ),
        ),
      ),
    ),
  );
  await _frames(tester);
  return rentals;
}

void main() {
  testWidgets('a place is rented to a billing customer; the cheapest total of its prices is charged', (tester) async {
    final rentals = await _pump(
      tester,
      (context) => RentOutTask(
        workspaceId: 'ws-1',
        officeId: 'o-1',
        title: 'Studio',
        startsAt: DateTime(2026, 12, 12, 8),
        endsAt: DateTime(2026, 12, 12, 18),
      ).open(context),
    );
    await tester.tap(_key('open'));
    await _frames(tester);
    expect(find.text(_en.spaceRentalTaskTitle('Studio')), findsOneWidget);
    await tester.tap(_key('space-rent-out-confirm'));
    await _frames(tester);
    expect(rentals.rentals, isEmpty, reason: 'no customer chosen yet');
    await tester.tap(_key('space-rent-out-customer'));
    await _frames(tester);
    expect(find.text('Old Tenant'), findsNothing, reason: 'an archived customer is not offered');
    await tester.tap(find.text('Atelier Lumi').last);
    await _frames(tester);
    await tester.tap(_key('space-rent-out-confirm'));
    await _frames(tester);
    expect(rentals.rentals.single.customerId, 'c-1');
    expect(rentals.rentals.single.amountCents, 15000, reason: 'the day is cheaper than ten hours');
    expect(find.text(_en.spaceRentalDone('Atelier Lumi')), findsOneWidget);
  });

  testWidgets('an office\'s prices are set as a task: per hour, half day and day', (tester) async {
    final rentals = await _pump(
      tester,
      (context) => const SpaceRentalFeesTask(
        workspaceId: 'ws-1',
        currency: 'EUR',
        place: (id: 'o-2', name: 'Cabine', levelName: 'Rez', isLevel: false),
        fees: [],
      ).open(context),
    );
    await tester.tap(_key('open'));
    await _frames(tester);
    await tester.enterText(_key('space-rental-fee-half_day'), '90');
    await tester.tap(_key('space-rental-save'));
    await _frames(tester);
    final fees = await rentals.fees('ws-1');
    expect(fees.where((f) => f.of('o-2')).map((f) => (f.unit, f.feeCents)), [(RoomFeeUnit.halfDay, 9000)]);
    expect(find.text(_en.spaceRentalFeesSaved), findsOneWidget);
  });

  testWidgets('Rent out is offered to who manages billing, with the rental and the billing customers on', (tester) async {
    final button = SpaceRentOutButton(officeId: 'o-1', title: 'Studio', initial: (start: _start, end: _end));
    await _pump(tester, (_) async => null, child: button);
    expect(_key('space-rent-out'), findsOneWidget);
    await _pump(tester, (_) async => null, child: button, rights: const {});
    expect(_key('space-rent-out'), findsNothing, reason: 'without the billing right');
    await _pump(tester, (_) async => null, child: button, features: const {WorkspaceFeature.spaceRental});
    expect(_key('space-rent-out'), findsNothing, reason: 'without the billing customers');
  });

  test('a rental\'s refusals are said in their own words', () {
    expect(rentalRefusalText(_en, const Refusal(code: DkCode.dkk38)), _en.spaceRentalNoFee);
    expect(rentalRefusalText(_en, const Refusal(code: DkCode.dkk39)), _en.spaceRentalCustomerGone);
    expect(rentalRefusalText(_en, const Refusal(code: DkCode.dkk37)), _en.bookingPlaceHoldsClass);
    expect(rentalRefusalText(_en, const Refusal(code: PgCode.exclusionViolation)), _en.spaceRentalTaken);
  });
}

final _start = DateTime(2026, 12, 12, 8);
final _end = DateTime(2026, 12, 12, 18);
