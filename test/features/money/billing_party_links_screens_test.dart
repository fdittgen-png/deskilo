// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4168 -- a billing customer linked to the business it is, as both sides use
// it, on a phone (390) and a desk (1440):
//   * the business asked reads who asks and for which customer, confirms or
//     refuses, and ends a confirmed link; a list it may not read says so and
//     is never "nobody asked";
//   * the business makes a link code (#4565): shown once, copied, listed with
//     the day it stops working, and revoked;
//   * the seller asks from the customer's row with the code the business gave
//     it: a text that is no code is refused before anything is sent, in the
//     same words as a code of no business; a live link shows where it stands
//     and can be ended; a confirmed one marks the row as linked;
//   * the way to the codes and the requests is shown to an admin only.
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/data/fake_billing_party_links.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/billing_party_link.dart';
import 'package:deskilo/features/money/presentation/screens/billing_customers_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_links_screen.dart';
import 'package:deskilo/features/money/presentation/widgets/link_code_dialog.dart';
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
import '../../helpers/record_row_action.dart';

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

/// #4565 -- the fake answers in microtasks: a frame for the answer, another for
/// the reread it causes, then a dialog route's whole transition. Fixed frames, not
/// a settle, so the screens test keeps its settle budget.
Future<void> _frames(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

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

        await tapRowAction(tester, 'customer-link', 'confirm', 'link-1');
        // the question first: this business makes no supplier of it
        await tester.tap(find.byKey(const ValueKey('business-link-none')));
        await tester.tap(find.byKey(const ValueKey('business-link-confirm')));
        await _frames(tester);
        await tester.tap(find.byKey(const ValueKey('business-link-close')));
        await _frames(tester);
        expect(links.calls, contains('decide'));
        expect(find.textContaining(_en.businessLinkStateConfirmed), findsOneWidget);
        expect(await rowOffers(tester, 'customer-link', 'confirm', 'link-1'), isFalse);

        await tapRowAction(tester, 'customer-link', 'end', 'link-1');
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
        await tapRowAction(tester, 'customer-link', 'refuse', 'link-2');
        expect(find.textContaining(_en.businessLinkStateRefused), findsOneWidget);
        expect(await rowOffers(tester, 'customer-link', 'end', 'link-2'), isFalse);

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

      testWidgets('the business makes a code, shown once and copied, then '
          'revokes it', (tester) async {
        _size(tester, width);
        late FakeBillingPartyLinkRepository links;
        await pumpApp(
          tester,
          const CustomerLinksScreen(),
          overrides: [
            ...standardTestOverrides(),
            billingPartyLinkRepositoryProvider.overrideWith(
              (ref) => links = FakeBillingPartyLinkRepository(businesses: {}),
            ),
          ],
        );
        await _frames(tester);
        expect(find.byKey(const ValueKey('customer-link-codes-empty')), findsOneWidget);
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

        await tester.tap(find.byKey(const ValueKey('customer-link-code-make')));
        await _frames(tester);
        expect(links.calls, contains('makeCode'));
        expect(find.byType(LinkCodeDialog), findsOneWidget);
        final shown = tester
            .widget<SelectableText>(find.byKey(const ValueKey('customer-link-code-value')))
            .data!;
        expect(billingPartyLinkCodeOf(shown), isNotNull, reason: 'a code as the server reads one');
        await tester.tap(find.byKey(const ValueKey('customer-link-code-copy')));
        await tester.pump();
        expect(copied, shown, reason: 'the code shown is the code copied');
        expect(find.text(_en.businessLinkCodeCopied), findsOneWidget);
        expect(
          find.bySemanticsLabel(shown.replaceAll('-', '').split('').join(' ')),
          findsOneWidget,
          reason: 'a screen reader says one sign at a time',
        );
        await tester.tap(find.byKey(const ValueKey('customer-link-code-close')));
        await _frames(tester);
        expect(find.byKey(const ValueKey('customer-link-code-value')), findsNothing,
            reason: 'shown once: the list never shows a code');
        expect(find.textContaining(_en.businessLinkCodeOpen('')), findsOneWidget);
        expect(tester.takeException(), isNull, reason: 'nothing overflows');

        final id = (await links.codesOf(_workspaceOf(tester, CustomerLinksScreen))).single.id;
        await tapRowAction(tester, 'customer-link-code', 'revoke', id);
        expect(links.calls, contains('revokeCode'));
        expect(find.text(_en.businessLinkCodeRevoked), findsOneWidget);
        expect(await rowOffers(tester, 'customer-link-code', 'revoke', id), isFalse);
      });

      testWidgets('the seller asks from the customer\'s row; a text that is no '
          'code is refused before anything is sent', (tester) async {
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

        // the customer's record, then the door of its link
        await tester.tap(find.byKey(const ValueKey('billing-customer-row-c-lindner')));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.byKey(const ValueKey('billing-customer-link-c-lindner')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('billing-customer-link-c-lindner')));
        await tester.pumpAndSettle();
        expect(find.text(_en.billingCustomerLinkIntro), findsOneWidget);
        // the task says it, and the record under it
        expect(find.text(_en.billingCustomerLinkNone), findsWidgets);

        final code = (await links.makeCode(_practice, 'code-1')).text!;
        await tester.enterText(find.byKey(const ValueKey('billing-link-code')), 'Lindner');
        await tester.tap(find.byKey(const ValueKey('billing-link-ask')));
        await tester.pumpAndSettle();
        expect(find.text(_en.billingCustomerLinkTarget), findsOneWidget);
        expect(links.calls, isNot(contains('request')), reason: 'nothing was sent');

        await tester.enterText(
          find.byKey(const ValueKey('billing-link-code')),
          ' ${code.toLowerCase()} ',
        );
        await tester.tap(find.byKey(const ValueKey('billing-link-ask')));
        await tester.pumpAndSettle();
        expect(links.calls, contains('request'));
        expect(find.textContaining(_en.businessLinkStateRequested), findsWidgets);
        expect(find.byKey(const ValueKey('billing-link-ask')), findsNothing);
        expect(tester.takeException(), isNull, reason: 'nothing overflows');

        // ending asks first, naming the customer; a no ends nothing
        await tester.tap(find.byKey(const ValueKey('billing-link-end')));
        await tester.pumpAndSettle();
        expect(find.text(_en.billingCustomerLinkEndAsk('Lindner Beratung')), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('billing-link-end-cancel')));
        await tester.pumpAndSettle();
        expect(links.calls, isNot(contains('revoke')));
        await tester.tap(find.byKey(const ValueKey('billing-link-end')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('billing-link-end-confirm')));
        await tester.pumpAndSettle();
        expect(find.text(_en.billingCustomerLinkNone), findsWidgets);
      });

      testWidgets('a confirmed link marks the row as linked',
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
        // a phone's card names the link; the table has a column of that name with the state in it
        expect(
          find.textContaining(width == 390 ? _en.linkedBusinessTitle : _en.businessLinkStateConfirmed),
          findsOneWidget,
        );

        // #4640 -- the link itself names the business that confirmed it
        await tester.tap(find.byKey(const ValueKey('billing-customer-row-c-lindner')));
        await _frames(tester);
        await tester.ensureVisible(find.byKey(const ValueKey('billing-customer-link-c-lindner')));
        await _frames(tester);
        await tester.tap(find.byKey(const ValueKey('billing-customer-link-c-lindner')));
        await _frames(tester);
        expect(
          tester.widget<Text>(find.byKey(const ValueKey('billing-link-live-title'))).data,
          _en.linkedBusinessWith('Lindner Beratung GmbH'),
        );
      });
    });
  }

  for (final admin in const [true, false]) {
    testWidgets(admin
        ? 'an admin reaches the link codes and the requests'
        : 'a member who is no admin sees neither', (tester) async {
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
      for (final key in ['business-link-codes', 'business-links-asked']) {
        expect(find.byKey(ValueKey(key)), admin ? findsOneWidget : findsNothing, reason: key);
      }
      if (admin) expect(find.text(_en.businessLinkCodesSubtitle), findsOneWidget);
    });
  }
}
