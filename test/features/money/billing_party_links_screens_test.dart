// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4168 -- a billing customer linked to the business it is, as both sides use
// it, on a phone (390) and a desk (1440):
//   * the business asked reads who asks and for which customer, confirms or
//     refuses, and ends a confirmed link; a list it may not read says so and
//     is never "nobody asked";
//   * the seller asks from the customer's row with the id the business gave
//     it: an id that is no id is refused before anything is sent, in the same
//     words as an id of no business; a live link shows where it stands and can
//     be ended; a confirmed one marks the row "Verified business";
//   * the business id is shown to an admin only, with its copy button.
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/data/fake_billing_party_links.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/billing_party_link.dart';
import 'package:deskilo/features/money/presentation/screens/billing_customers_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_links_screen.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/presentation/widgets/business_link_tiles.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();

const _seller = 'ws-seller';
const _practice = '6f1d2c3b-4a5e-4f60-8a7b-9c0d1e2f3a4b';

const _lindner = BillingParty(
  subjectId: 'c-lindner',
  revision: 1,
  capacity: 'business',
  draft: BillingPartyDraft(company: 'Lindner Beratung', countryCode: 'DE'),
);

String _workspaceOf(WidgetTester tester, Type screen) =>
    ProviderScope.containerOf(
      tester.element(find.byType(screen)),
    ).read(currentWorkspaceProvider).value!.id;

void _size(WidgetTester tester, double width) {
  tester.view.physicalSize = Size(width, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  for (final width in const [390.0, 1440.0]) {
    group('at $width', () {
      testWidgets('the business asked confirms a request, then ends the link',
          (tester) async {
        _size(tester, width);
        late FakeBillingPartyLinkRepository links;
        await pumpApp(
          tester,
          const CustomerLinksScreen(),
          overrides: [
            ...standardTestOverrides(),
            billingPartyLinkRepositoryProvider.overrideWith((ref) {
              final here = ref.read(currentWorkspaceProvider).value!.id;
              return links = FakeBillingPartyLinkRepository(
                businesses: {_seller: 'Kessler Conseil', here: 'Here'},
              )..seed(
                  _seller,
                  'Lindner Beratung',
                  BillingPartyLink(
                    id: 'link-1',
                    subjectId: 'c-lindner',
                    targetWorkspaceId: here,
                    state: BillingPartyLinkState.requested,
                    requestedAt: DateTime.utc(2026, 11, 20),
                  ),
                );
            }),
          ],
        );
        await tester.pumpAndSettle();
        expect(find.text(_en.businessLinksAskedIntro), findsOneWidget);
        expect(
          find.text(_en.businessLinkAskedLine('Kessler Conseil', 'Lindner Beratung')),
          findsOneWidget,
        );
        expect(find.textContaining(_en.businessLinkStateRequested), findsOneWidget);
        expect(tester.takeException(), isNull, reason: 'nothing overflows');

        await tester.tap(find.byKey(const ValueKey('customer-link-confirm-link-1')));
        await tester.pumpAndSettle();
        expect(links.calls, contains('decide'));
        expect(find.textContaining(_en.businessLinkStateConfirmed), findsOneWidget);
        expect(find.byKey(const ValueKey('customer-link-confirm-link-1')), findsNothing);

        await tester.tap(find.byKey(const ValueKey('customer-link-end-link-1')));
        await tester.pumpAndSettle();
        expect(find.textContaining(_en.businessLinkStateRevoked), findsOneWidget);
      });

      testWidgets('a refusal is a refusal, and someone who may not read the '
          'requests is told so, never shown "nobody asked"', (tester) async {
        _size(tester, width);
        late FakeBillingPartyLinkRepository links;
        await pumpApp(
          tester,
          const CustomerLinksScreen(),
          overrides: [
            ...standardTestOverrides(),
            billingPartyLinkRepositoryProvider.overrideWith((ref) {
              final here = ref.read(currentWorkspaceProvider).value!.id;
              return links = FakeBillingPartyLinkRepository(
                businesses: {_seller: 'Kessler Conseil', here: 'Here'},
              )..seed(
                  _seller,
                  'Lindner Beratung',
                  BillingPartyLink(
                    id: 'link-2',
                    subjectId: 'c-lindner',
                    targetWorkspaceId: here,
                    state: BillingPartyLinkState.requested,
                    requestedAt: DateTime.utc(2026, 11, 20),
                  ),
                );
            }),
          ],
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('customer-link-refuse-link-2')));
        await tester.pumpAndSettle();
        expect(find.textContaining(_en.businessLinkStateRefused), findsOneWidget);
        expect(find.byKey(const ValueKey('customer-link-end-link-2')), findsNothing);

        links.isAdminOf = (_) => false;
        ProviderScope.containerOf(
          tester.element(find.byType(CustomerLinksScreen)),
        ).invalidate(askedBillingPartyLinksProvider(
          _workspaceOf(tester, CustomerLinksScreen),
        ));
        await tester.pumpAndSettle();
        expect(find.text(_en.businessLinkNotAllowed), findsOneWidget);
        expect(find.byKey(const ValueKey('customer-links-empty')), findsNothing);
      });

      testWidgets('the seller asks from the customer\'s row; an id that is no '
          'id is refused before anything is sent', (tester) async {
        _size(tester, width);
        final customers = FakeBillingCustomerRepository();
        late FakeBillingPartyLinkRepository links;
        await pumpApp(
          tester,
          const BillingCustomersScreen(),
          overrides: [
            ...standardTestOverrides(),
            billingCustomerRepositoryProvider.overrideWithValue(customers),
            billingPartyLinkRepositoryProvider.overrideWith((ref) {
              final here = ref.read(currentWorkspaceProvider).value!.id;
              return links = FakeBillingPartyLinkRepository(
                businesses: {here: 'Here', _practice: 'Lindner Beratung GmbH'},
              )..customerNames['c-lindner'] = 'Lindner Beratung';
            }),
          ],
        );
        await tester.pumpAndSettle();
        final here = _workspaceOf(tester, BillingCustomersScreen);
        customers.seed(here, _lindner);
        ProviderScope.containerOf(
          tester.element(find.byType(BillingCustomersScreen)),
        ).invalidate(billingCustomersProvider(here));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('billing-customer-link-c-lindner')));
        await tester.pumpAndSettle();
        expect(find.text(_en.billingCustomerLinkIntro), findsOneWidget);
        expect(find.text(_en.billingCustomerLinkNone), findsOneWidget);

        await tester.enterText(find.byKey(const ValueKey('billing-link-id')), 'Lindner');
        await tester.tap(find.byKey(const ValueKey('billing-link-ask')));
        await tester.pumpAndSettle();
        expect(find.text(_en.billingCustomerLinkTarget), findsOneWidget);
        expect(links.calls, isNot(contains('request')), reason: 'nothing was sent');

        await tester.enterText(
          find.byKey(const ValueKey('billing-link-id')),
          ' ${_practice.toUpperCase()} ',
        );
        await tester.tap(find.byKey(const ValueKey('billing-link-ask')));
        await tester.pumpAndSettle();
        expect(links.calls, contains('request'));
        expect(find.text(_en.businessLinkStateRequested), findsOneWidget);
        expect(find.byKey(const ValueKey('billing-link-ask')), findsNothing);
        expect(tester.takeException(), isNull, reason: 'nothing overflows');

        await tester.tap(find.byKey(const ValueKey('billing-link-end')));
        await tester.pumpAndSettle();
        expect(find.text(_en.billingCustomerLinkNone), findsOneWidget);
      });

      testWidgets('a confirmed link marks the row "Verified business"',
          (tester) async {
        _size(tester, width);
        final customers = FakeBillingCustomerRepository();
        await pumpApp(
          tester,
          const BillingCustomersScreen(),
          overrides: [
            ...standardTestOverrides(),
            billingCustomerRepositoryProvider.overrideWithValue(customers),
            billingPartyLinkRepositoryProvider.overrideWith((ref) {
              final here = ref.read(currentWorkspaceProvider).value!.id;
              return FakeBillingPartyLinkRepository(
                businesses: {here: 'Here', _practice: 'Lindner Beratung GmbH'},
              )..seed(
                  here,
                  'Lindner Beratung',
                  BillingPartyLink(
                    id: 'link-3',
                    subjectId: 'c-lindner',
                    targetWorkspaceId: _practice,
                    state: BillingPartyLinkState.confirmed,
                    requestedAt: DateTime.utc(2026, 11, 20),
                  ),
                );
            }),
          ],
        );
        await tester.pumpAndSettle();
        final here = _workspaceOf(tester, BillingCustomersScreen);
        customers.seed(here, _lindner);
        ProviderScope.containerOf(
          tester.element(find.byType(BillingCustomersScreen)),
        ).invalidate(billingCustomersProvider(here));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('billing-customer-verified-c-lindner')),
          findsOneWidget,
        );
        expect(find.textContaining(_en.billingCustomerLinkVerified), findsOneWidget);
      });
    });
  }

  for (final admin in const [true, false]) {
    testWidgets(admin
        ? 'an admin reads the business id, copies it and reaches the requests'
        : 'a member who is no admin sees no business id', (tester) async {
      _size(tester, 390);
      await pumpApp(
        tester,
        const Scaffold(body: BusinessLinkTiles(helpTopic: 'workspace')),
        overrides: [
          ...standardTestOverrides(),
          myMemberProvider.overrideWith(
            (ref) async => Member(
              id: 'm-1',
              workspaceId: 'ws-1',
              userId: 'u-1',
              isAdmin: admin,
              isOwner: false,
              status: MemberStatus.active,
            ),
          ),
        ],
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('business-link-id-value')),
        admin ? findsOneWidget : findsNothing,
      );
      expect(
        find.byKey(const ValueKey('business-links-asked')),
        admin ? findsOneWidget : findsNothing,
      );
      if (!admin) return;
      expect(find.text(_en.businessLinkIdSubtitle), findsOneWidget);
      // Clipboard.setData awaits the platform channel, which has no handler
      // in a widget test: answer it, and keep what was copied.
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map<Object?, Object?>)['text'] as String?;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null),
      );
      final shown = tester
          .widget<SelectableText>(find.byKey(const ValueKey('business-link-id-value')))
          .data;
      await tester.tap(find.byKey(const ValueKey('business-link-id-copy')));
      await tester.pump();
      expect(copied, shown, reason: 'the id shown is the id copied');
      expect(find.text(_en.businessLinkIdCopied), findsOneWidget);
    });
  }
}
