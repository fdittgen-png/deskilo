// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What this business rents from those that hold it as a linked customer, on the page of linked businesses: the place, the
// times and the charge of each rental, no section where nothing is rented, and a failed read that can be tried again.
import 'package:deskilo/core/demo/data/fake_billing_party_links.dart';
import 'package:deskilo/core/privacy/recording_providers.dart';
import 'package:deskilo/features/money/domain/billing_party_link.dart';
import 'package:deskilo/features/money/presentation/screens/customer_links_screen.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/workspace/providers/member_display_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

/// What is rented; the read fails while [failure] stands.
class _Links extends Fake implements BusinessLinkRepository {
  _Links(this.rented);

  final List<LinkedRentals> rented;
  Exception? failure;
  int reads = 0;

  @override
  Future<List<LinkedRentals>> rentalsOf(String workspaceId) async {
    reads++;
    if (failure case final error?) throw error;
    return rented;
  }
}

final _room = LinkedRental(
  place: 'Blue room', from: DateTime.utc(2026, 12, 22, 9), until: DateTime.utc(2026, 12, 22, 12), chargeCents: 4500,
  currency: 'EUR',
);
final _desk = LinkedRental(
  place: 'Desk 4', from: DateTime.utc(2026, 12, 23, 9), until: DateTime.utc(2026, 12, 23, 18), chargeCents: null,
  currency: 'EUR',
);
LinkedRentals _of(String business, List<LinkedRental> rentals) =>
    LinkedRentals(linkId: 'l-$business', business: business, rentals: rentals);

final _section = find.byKey(const ValueKey('linked-rentals'));
final _retry = find.byKey(const ValueKey('linked-rentals-retry'));

/// Opens the page of linked businesses in a window [width] wide.
Future<void> _page(WidgetTester tester, _Links links, {
  double width = 390, double? textScale, bool mayRead = true, bool filming = false,
}) async {
  await pumpApp(
    tester,
    const CustomerLinksScreen(),
    size: Size(width, 1200),
    textScale: textScale,
    overrides: [
      ...standardTestOverrides(),
      billingPartyLinkRepositoryProvider.overrideWithValue(FakeBillingPartyLinkRepository(businesses: const {})),
      businessLinkRepositoryProvider.overrideWithValue(links),
      mayManagePurchasesProvider.overrideWithValue(mayRead),
      if (filming) recordingPrivacyProvider.overrideWithValue(true),
    ],
  );
  await tester.pumpAndSettle();
}

void main() {
  for (final (width, scale) in const [(390.0, 2.0), (768.0, 1.0), (1440.0, 1.0)]) {
    testWidgets('each business with its rentals at $width px, text $scale', (tester) async {
      await _page(tester, _Links([_of('Atelier Plume', [_room, _desk]), _of('Numa', const [])]), width: width, textScale: scale);
      await tester.ensureVisible(find.text('Desk 4'));
      expect(find.text('Atelier Plume'), findsOneWidget);
      expect(find.text('Blue room'), findsOneWidget);
      expect(find.textContaining('until'), findsNWidgets(2));
      expect(find.textContaining('45.00'), findsOneWidget);
      expect(find.text('no charge yet'), findsOneWidget);
      expect(find.text('Numa'), findsNothing, reason: 'nothing is rented there');
    });
  }

  testWidgets('nothing rented: no section', (tester) async {
    final links = _Links([_of('Numa', const [])]);
    await _page(tester, links);
    expect(links.reads, 1);
    expect(_section, findsNothing);
  });

  testWidgets('a failed read says so, and Try again reads it', (tester) async {
    final links = _Links([_of('Atelier Plume', [_room])])..failure = const FormatException('broken');
    await _page(tester, links);
    await tester.ensureVisible(_retry);
    links.failure = null;
    await tester.tap(_retry);
    await tester.pumpAndSettle();
    expect(find.text('Blue room'), findsOneWidget);
  });

  testWidgets('who may not manage purchases is not asked about them', (tester) async {
    final links = _Links([_of('Atelier Plume', [_room])]);
    await _page(tester, links, mayRead: false);
    expect(links.reads, 0);
    expect(_section, findsNothing);
  });

  testWidgets('while filming, no business is named', (tester) async {
    await _page(tester, _Links([_of('Atelier Plume', [_room])]), filming: true);
    expect(_section, findsOneWidget);
    expect(find.text('Atelier Plume'), findsNothing);
  });
}
