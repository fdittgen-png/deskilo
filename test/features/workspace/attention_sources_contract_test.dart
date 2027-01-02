// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The contract every source of What needs you keeps, run over every source
// the app registers: switched off or not permitted, it gives no line and its
// read is not called; with nothing waiting, no line; with n waiting, one line
// counting n with the oldest wait (a decision on an event, or a setup step,
// stays one line each); and its line opens a registered route whose guard lets
// the same person in. A source registered without a fixture here fails the
// first test, so a new kind of work cannot join the list unproven.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/closed_page_notice.dart';
import 'package:deskilo/app/demo_business_move.dart';
import 'package:deskilo/app/demo_old_records.dart';
import 'package:deskilo/app/route_access.dart';
import 'package:deskilo/app/route_classes.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/backend/operation_context.dart';
import 'package:deskilo/core/demo/data/fake_remote_links.dart';
import 'package:deskilo/core/demo/data/fake_remote_orders.dart';
import 'package:deskilo/core/demo/data/fake_stopped_outside.dart';
import 'package:deskilo/core/demo/data/instance_repository.dart';
import 'package:deskilo/core/demo/data/local_setup_repository.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/auth/domain/database_capabilities.dart';
import 'package:deskilo/features/auth/providers/auth_providers.dart';
import 'package:deskilo/features/directory/domain/messenger.dart';
import 'package:deskilo/features/directory/providers/blocks_providers.dart';
import 'package:deskilo/features/events/domain/left_out_invoice.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/events/providers/event_providers.dart';
import 'package:deskilo/features/mcp/domain/mcp_access_status.dart';
import 'package:deskilo/features/mcp/domain/mcp_context.dart';
import 'package:deskilo/features/mcp/providers/mcp_providers.dart';
import 'package:deskilo/features/members/domain/whatsapp_group.dart';
import 'package:deskilo/features/members/providers/whatsapp_group_providers.dart';
import 'package:deskilo/features/money/domain/accounting_connection.dart';
import 'package:deskilo/features/money/domain/accounting_target.dart';
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:deskilo/features/money/domain/bank/bank_statement.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/billing_party_link.dart';
import 'package:deskilo/features/money/domain/counterpart.dart' show CounterpartSide;
import 'package:deskilo/features/money/domain/einvoice_inbox.dart';
import 'package:deskilo/features/money/domain/finance_overview.dart';
import 'package:deskilo/features/money/domain/party_link.dart';
import 'package:deskilo/features/money/domain/payment_intent.dart';
import 'package:deskilo/features/money/domain/payment_left_open.dart';
import 'package:deskilo/features/money/domain/price_units.dart';
import 'package:deskilo/features/money/domain/purchase_approval_reads.dart';
import 'package:deskilo/features/money/domain/rental_charges.dart';
import 'package:deskilo/features/money/domain/settlement_fetch.dart';
import 'package:deskilo/features/money/providers/accounting_connection_providers.dart';
import 'package:deskilo/features/money/providers/bank_statement_providers.dart'
    show bankStatementsProvider;
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/customer_rentals_providers.dart';
import 'package:deskilo/features/money/providers/einvoice_arrival_providers.dart';
import 'package:deskilo/features/money/providers/einvoice_inbox_providers.dart';
import 'package:deskilo/features/money/providers/finance_overview_provider.dart';
import 'package:deskilo/features/money/providers/goods_proof_providers.dart';
import 'package:deskilo/features/money/providers/link_limit_notice_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/payments_left_open_provider.dart';
import 'package:deskilo/features/money/providers/purchase_approval_provider.dart';
import 'package:deskilo/features/money/providers/rental_charge_providers.dart';
import 'package:deskilo/features/money/providers/settlement_review_providers.dart';
import 'package:deskilo/features/money/providers/vat_declaration_providers.dart';
import 'package:deskilo/features/profile/application/privacy_admin.dart';
import 'package:deskilo/features/reservations/domain/booking_intent.dart';
import 'package:deskilo/features/reservations/providers/reservation_providers.dart';
import 'package:deskilo/features/sessions/domain/session_booking.dart';
import 'package:deskilo/features/sessions/providers/member_absence_providers.dart';
import 'package:deskilo/features/sessions/providers/open_places_providers.dart';
import 'package:deskilo/features/sessions/providers/session_booking_providers.dart';
import 'package:deskilo/features/stock/domain/stock_cycle_counts.dart';
import 'package:deskilo/features/stock/domain/stock_operations.dart';
import 'package:deskilo/features/stock/domain/stock_reorder.dart';
import 'package:deskilo/features/stock/domain/stock_reversals.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/features/workspace/domain/attention.dart';
import 'package:deskilo/features/workspace/domain/business_move.dart';
import 'package:deskilo/features/workspace/domain/instance_responsibles.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/setup_status.dart';
import 'package:deskilo/features/workspace/domain/stopped_outside.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/presentation/widgets/attention_lines.dart';
import 'package:deskilo/features/workspace/providers/attention_changes.dart';
import 'package:deskilo/features/workspace/providers/attention_providers.dart';
import 'package:deskilo/features/workspace/providers/attention_sources.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:deskilo_vat_declaration/deskilo_vat_declaration.dart';
import 'package:flutter/widgets.dart' show Size;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/test_workspace_context.dart';

final _now = DateTime.utc(2026, 12, 10, 9);

/// The day thing [i] has waited since: thing 0 the newest, so with n waiting
/// the oldest is thing n - 1.
DateTime _since(int i) => _now.subtract(Duration(days: i + 1));

/// How a source answers for the work waiting.
enum _Shape {
  /// One line for the whole kind of work, counting it.
  count,

  /// One line per thing (a decision on one event, a setup step).
  perRecord,

  /// One line that has no count: the work is one thing.
  single,
}

/// What makes a source's work wait in a test.
class _Fixture {
  const _Fixture(this.shape, this.scope, {this.aged = true, this.most = 3});

  final _Shape shape;

  /// The overrides under which [n] things wait (none for 0).
  final List<Override> Function(int n) scope;

  /// Whether the work has a known age: then the line's age is the oldest
  /// wait, else it prints none.
  final bool aged;

  /// The most things the "waiting" case has at once.
  final int most;

  /// How many things wait in the "waiting" case.
  int get n => shape == _Shape.single ? 1 : most;
}

/// The sources whose things are one line that counts them.
const _counted = {
  StoppedSource.accountingTransfers: StoppedKind.transfer,
  StoppedSource.accountingUnclear: StoppedKind.unclear,
  StoppedSource.passNotices: StoppedKind.passNotice,
  StoppedSource.roomNotices: StoppedKind.roomNotice,
};

/// [n] things that stopped outside in [source]; those of [_counted] are one line that counts them.
FakeStoppedOutside _stoppedOutside(StoppedSource source, int n) => FakeStoppedOutside(
  now: () => _now,
  facts: [
    if (_counted[source] case final what? when n > 0)
      (source: source, row: StoppedOutside(what: what, since: _since(n - 1), count: n), open: true, tries: false)
    else if (!_counted.containsKey(source))
      for (var i = 0; i < n; i++)
        (source: source, row: StoppedOutside(what: StoppedKind.unknown, since: _since(i), id: 'x-$i', target: 't-$i'), open: true, tries: false),
  ],
);

/// A rental of the customer number [i] that no invoice has taken, for two hours from [startsAt].
RentalToInvoice _rental(int i, DateTime startsAt) => RentalToInvoice(
  chargeId: 'charge-$i',
  reservationId: 'rental-$i',
  memberId: 'customer-$i',
  customer: 'Customer $i',
  place: 'Room 1',
  startsAt: startsAt,
  endsAt: startsAt.add(const Duration(hours: 2)),
  unit: PriceUnit.hour,
  units: 2,
  unitFeeCents: 600,
  amountCents: 1200,
  vatPercent: 20,
  currency: 'EUR',
);

/// A business in France, which reports its sales by the kind of its customers.
FakeWorkspaceRepository _frenchBusiness() {
  final workspace = FakeWorkspaceRepository.withWorkspace();
  workspace.workspaces[0] = workspace.workspaces.first.copyWith(countryCode: 'FR');
  return workspace;
}

final _fixtures = <String, _Fixture>{
  'events': _Fixture(
    _Shape.perRecord,
    (n) => [
      ...standardTestOverrides(
        workspace: FakeWorkspaceRepository.withWorkspace(),
      ),
      myPendingEventsProvider.overrideWith(
        (ref) async => [
          for (var i = 0; i < n; i++)
            WorkspaceEvent(
              id: 'event-$i',
              workspaceId: 'ws-1',
              type: EventType.reservation,
              action: EventAction.created,
              actorMemberId: 'member-$i',
              subjectMemberId: 'member-$i',
              payload: const {},
              status: EventStatus.pending,
              createdAt: _since(i),
            ),
        ],
      ),
    ],
  ),
  'paymentsLeftOpen': _Fixture(
    _Shape.perRecord,
    (n) => [
      ...standardTestOverrides(workspace: FakeWorkspaceRepository.withWorkspace()),
      paymentsLeftOpenProvider.overrideWith(
        (ref, id) async => [
          for (var i = 0; i < n; i++)
            PaymentLeftOpen(
              invoiceId: 'invoice-$i', number: 'A$i', paymentId: 'payment-$i', payerId: 'member-2', amountCents: 6000,
              reason: LeftOutReason.used, leftCents: 0, currency: 'EUR', paidOn: _since(i),
            ),
        ],
      ),
    ],
  ),
  'members': _Fixture(
    _Shape.count,
    (n) => [
      ...standardTestOverrides(
        workspace: FakeWorkspaceRepository.withWorkspace(),
      ),
      workspaceMembersProvider.overrideWith(
        (ref) async => [
          for (var i = 0; i < n; i++)
            Member(
              id: 'asking-$i',
              workspaceId: 'ws-1',
              userId: 'user-$i',
              isAdmin: false,
              isOwner: false,
              status: MemberStatus.pending,
              system: SystemColumns(createdAt: _since(i)),
            ),
        ],
      ),
    ],
  ),
  'features': _Fixture(_Shape.count, aged: false, (n) {
    final repo = FakeWorkspaceRepository.withWorkspace();
    const held = [
      WorkspaceFeature.levelBooking,
      WorkspaceFeature.adminSeatBlocking,
      WorkspaceFeature.parking,
    ];
    repo.workspaces[0] = repo.workspaces[0].copyWith(
      // Everything stored off but the first n places' choices, which then
      // wait for the places to book: one prerequisite, n held back.
      featureFlags: {
        for (final f in WorkspaceFeature.values) f.dbKey: false,
        for (final (i, f) in held.indexed) f.dbKey: i < n,
      },
    );
    return standardTestOverrides(workspace: repo);
  }),
  'setup': _Fixture(
    _Shape.perRecord,
    aged: false,
    // The guide names at most the two steps before its first goal.
    most: 2,
    (n) => standardTestOverrides(
      workspace: FakeWorkspaceRepository.withWorkspace(),
      localSetup: FakeLocalSetupRepository(
        status: SetupStatus.fromJson({
          'steps': [
            for (final (i, step) in const ['places', 'pricing'].indexed)
              {
                'step': step,
                'milestone': 'bookable',
                'required': true,
                'state': i < n ? 'needs_configuration' : 'ready',
                'route': '/setup/step/$step',
              },
          ],
          'milestones': [
            {
              'milestone': 'bookable',
              'applies': true,
              'required': 2,
              'ready': 2 - n,
              'reached': n == 0,
            },
          ],
          'first_goal': {
            'goal': 'place_booking',
            'steps': ['places', 'pricing'],
            'reached': false,
          },
        }),
      ),
    ),
  ),
  'language': _Fixture(_Shape.single, aged: false, (n) {
    final repo = FakeWorkspaceRepository.withWorkspace();
    repo.workspaces[0] = repo.workspaces[0].copyWith(
      countryCode: 'CH',
      defaultLocale: 'de',
      documentLanguageConfirmed: n == 0,
    );
    return standardTestOverrides(workspace: repo);
  }),
  'invoicing': _Fixture(
    _Shape.count,
    aged: false,
    (n) => [
      ...standardTestOverrides(
        workspace: FakeWorkspaceRepository.withWorkspace(),
      ),
      invoicingOverviewProvider.overrideWith(
        (ref) async => (
          period: '2026-11',
          toInvoice: [
            for (var i = 0; i < n; i++)
              (
                memberId: 'member-$i',
                name: 'Member $i',
                totalCents: 1200,
                kind: InvoiceKind.values.first,
                wasMember: null,
              ),
          ],
          open: const <OpenInvoiceEntry>[],
          unchecked: const <String>{},
        ),
      ),
    ],
  ),
  'rentals': _Fixture(
    _Shape.count,
    aged: false,
    (n) => [
      ...standardTestOverrides(
        workspace: FakeWorkspaceRepository.withWorkspace(),
        clock: FixedClock(_now),
      ),
      mayInvoiceRentalsProvider.overrideWithValue(true),
      rentalsToInvoiceProvider.overrideWith(
        (ref, id) async => [
          for (var i = 0; i < n; i++) _rental(i, _since(i)),
          // still to come: not waiting
          if (n == 0) _rental(n, _now.add(const Duration(days: 3))),
        ],
      ),
    ],
  ),
  'reversals': _Fixture(
    _Shape.count,
    (n) => standardTestOverrides(
      workspace: FakeWorkspaceRepository.withWorkspace(),
      money: DemoMoney()
        ..paymentIntents.addAll([
          for (var i = 0; i < n; i++)
            PaymentIntent(
              id: 'pi-$i',
              memberId: 'member-$i',
              provider: 'stripe',
              orderId: 'cs_$i',
              period: '2026-11',
              amountCents: 1200,
              status: 'reversed',
              createdAt: _since(i).subtract(const Duration(days: 1)),
              reference: 'PAY-2026-000$i',
              reversedAt: _since(i),
              reversalReason: 'charge.refunded',
            ),
        ]),
    ),
  ),
  'openClassPlaces': _Fixture(
    _Shape.count,
    (n) => [
      ...standardTestOverrides(
        workspace: FakeWorkspaceRepository.withWorkspace(),
        // the classes of the days before _now have started: their places wait
        clock: FixedClock(_now),
      ),
      openPlacesProvider.overrideWith(
        (ref, id) async => [
          if (n > 0)
            OpenPlaces(
              currency: 'EUR',
              places: n,
              openMinor: 2000 * n,
              oldestSessionId: 'session-1',
              oldestStartsAt: _since(n - 1),
            ),
        ],
      ),
    ],
  ),
  'purchaseApprovals': _Fixture(
    _Shape.count,
    aged: false,
    (n) => [
      ...standardTestOverrides(
        workspace: FakeWorkspaceRepository.withWorkspace(),
      ),
      purchaseApprovalPageProvider.overrideWith(
        (ref, key) async =>
            PurchaseApprovalPage(rows: const [], count: n, version: 'v$n'),
      ),
    ],
  ),
  'settlementReviews': _Fixture(
    _Shape.count,
    aged: false,
    (n) => [
      ...standardTestOverrides(
        workspace: FakeWorkspaceRepository.withWorkspace(),
      ),
      settlementReviewListProvider.overrideWith(
        (ref, id) async => [
          for (var i = 0; i < n; i++)
            SettlementReview(
              id: 'review-$i',
              settlementId: 'st_$i',
              reason: SettlementReviewReason.amountChanged,
            ),
          // Handled already: not waiting.
          SettlementReview(
            id: 'review-done',
            settlementId: 'st_done',
            reason: SettlementReviewReason.costsChanged,
            handledAt: _now,
          ),
        ],
      ),
    ],
  ),
  'customerKinds': _Fixture(
    _Shape.count,
    aged: false,
    (n) => [
      ...standardTestOverrides(workspace: _frenchBusiness()),
      billingCustomersProvider.overrideWith(
        (ref, id) async => [
          for (var i = 0; i < n; i++) BillingParty(subjectId: 'c$i', revision: 1, draft: BillingPartyDraft(lastName: 'Client $i')),
          // Said already: not waiting.
          const BillingParty(subjectId: 'said', revision: 1, draft: BillingPartyDraft(lastName: 'Petit'), capacity: 'consumer'),
        ],
      ),
    ],
  ),
  'linkedInvoices': _Fixture(
    _Shape.count,
    aged: false,
    (n) => [
      ...standardTestOverrides(workspace: FakeWorkspaceRepository.withWorkspace()),
      eInvoiceInboxProvider.overrideWith(
        (ref, id) async => [
          // n that wait, one decided, and one that came as a file alone
          for (var i = 0; i < n + 2; i++)
            InboxDocument(
              id: 'linked-$i',
              number: 'L-$i',
              issueDate: '2026-12-01',
              currency: 'EUR',
              supplierName: 'Linked $i',
              grossCents: 1200,
              status: i == n ? InboxStatus.matched : InboxStatus.received,
              isDelivered: i <= n,
            ),
        ],
      ),
    ],
  ),
  'eInvoiceInbox': _Fixture(
    _Shape.count,
    aged: false,
    (n) => [
      ...standardTestOverrides(
        workspace: FakeWorkspaceRepository.withWorkspace(),
      ),
      // one that cannot be read asks nothing of anybody
      eInvoiceDeliveriesProvider.overrideWith(
        (ref, id) async => const [EInvoiceDelivery(id: 'd1', state: DeliveryState.unreadable)],
      ),
      eInvoiceInboxProvider.overrideWith(
        (ref, id) async => [
          for (final (i, status) in [
            for (var i = 0; i < n; i++) InboxStatus.received,
            InboxStatus.matched,
            InboxStatus.rejected,
          ].indexed)
            InboxDocument(
              id: 'inbox-$i',
              number: 'S-$i',
              issueDate: '2026-12-01',
              currency: 'EUR',
              supplierName: 'Supplier $i',
              grossCents: 1200,
              status: status,
            ),
        ],
      ),
    ],
  ),
  'bankLines': _Fixture(
    _Shape.count,
    aged: false,
    (n) => [
      ...standardTestOverrides(
        workspace: FakeWorkspaceRepository.withWorkspace(),
      ),
      bankStatementsProvider.overrideWith(
        (ref, id) async => [
          // n movements waiting, over two statements, and one statement
          // whose movements are all done.
          for (final (i, open) in [n - n ~/ 2, n ~/ 2, 0].indexed)
            StoredBankStatement(
              id: 'statement-$i',
              format: BankFileFormat.values.first,
              account: 'CH00',
              currency: 'EUR',
              from: DateTime(2026, 10 + i),
              to: DateTime(2026, 10 + i, 28),
              lineCount: 10,
              openCount: open,
            ),
        ],
      ),
    ],
  ),
  'vatReturns': _Fixture(
    _Shape.count,
    (n) => [
      ...standardTestOverrides(
        workspace: FakeWorkspaceRepository.withWorkspace(),
      ),
      myMemberProvider.overrideWith(
        (ref) async => const Member(
          id: 'owner',
          workspaceId: 'ws-1',
          userId: 'user-owner',
          isAdmin: true,
          isOwner: true,
          status: MemberStatus.active,
        ),
      ),
      vatDeclarationsProvider.overrideWith(
        (ref) async => [
          for (final (i, status) in [
            for (var i = 0; i < n; i++) 'prepared',
            'filed',
          ].indexed)
            VatDeclaration(
              id: 'vat-$i',
              workspaceId: 'ws-1',
              periodStart: DateTime(2026, 1 + 3 * i),
              periodEnd: DateTime(2026, 4 + 3 * i, 0),
              status: status,
              lines: const [],
              totalNetCents: 0,
              totalVatCents: 0,
              currency: 'EUR',
              invoiceCount: 0,
              // The filed one is the oldest: its age is not a wait.
              createdAt: status == 'filed' ? _since(9) : _since(i),
            ),
        ],
      ),
    ],
  ),
  'goodsProofs': _Fixture(
    _Shape.count,
    aged: false,
    (n) => [
      ...standardTestOverrides(
        workspace: FakeWorkspaceRepository.withWorkspace(),
      ),
      invoicesProvider.overrideWith((ref) async => [Invoice.fromRow({
        'id': 'free-0', 'workspace_id': 'ws-1', 'member_id': 'c-1', 'issuer_member_id': 'm-1', 'number': 'F-0', 'issued_at': '2026-01-20T09:00:00Z',
        'period': '2026-01', 'title': 'Goods', 'total_cents': 3000, 'currency': 'EUR', 'member_name': 'Hafen GmbH', 'member_address': '',
        'workspace_name': 'Atelier', 'workspace_address': '', 'issuer_name': 'Ada', 'signature': '',
        'lines': [
          {'label': 'Mugs', 'amount_cents': 3000, 'commercial': {'schema_version': 1, 'version': 1, 'supply': 'goods', 'line_id': 'l-1', 'tax_facts': {
            'free_of_vat': {'kind': 'union', 'from': 'FR', 'to': 'DE', 'sender': 'business', 'delivered_on': '2026-01-20'}}}},
        ],
      }, clock: (at) => at)]),
      goodsProofsMissingProvider.overrideWith(
        (ref, id) async => [
          for (var i = 0; i < n; i++)
            (invoiceId: 'invoice-$i', number: 'F-$i', customer: 'Hafen GmbH', day: DateTime.utc(2026, 2, 10), due: true),
        ],
      ),
    ],
  ),
  'supplierLinkLimits': _Fixture(
    _Shape.perRecord,
    aged: false,
    (n) => [
      ...standardTestOverrides(
        workspace: FakeWorkspaceRepository.withWorkspace(),
      ),
      linkLimitNoticesProvider.overrideWith(
        (ref, key) async => [
          if (key.side == CounterpartSide.buyer)
            for (var i = 0; i < n; i++) (linkId: 'link-$i', subjectId: 'subject-$i', business: 'Atelier $i'),
        ],
      ),
    ],
  ),
  'customerLinkLimits': _Fixture(
    _Shape.perRecord,
    aged: false,
    (n) => [
      ...standardTestOverrides(
        workspace: FakeWorkspaceRepository.withWorkspace(),
      ),
      linkLimitNoticesProvider.overrideWith(
        (ref, key) async => [
          if (key.side == CounterpartSide.seller)
            for (var i = 0; i < n; i++) (linkId: 'link-$i', subjectId: 'subject-$i', business: 'Atelier $i'),
        ],
      ),
    ],
  ),
  'accountingConnections': _Fixture(
    _Shape.count,
    aged: false,
    (n) => [
      ...standardTestOverrides(
        workspace: FakeWorkspaceRepository.withWorkspace(),
      ),
      accountingConnectionsProvider.overrideWith(
        (ref, id) async => [
          for (final (i, status) in [
            for (var i = 0; i < n; i++) ConnectionStatus.expired,
            ConnectionStatus.connected,
          ].indexed)
            AccountingConnection(
              id: 'connection-$i',
              issuerSiteId: 'site-1',
              targetId: 'target-$i',
              authKind: AccountingAuthKind.oauth2,
              status: status,
            ),
        ],
      ),
    ],
  ),
  'stockLow': _Fixture(
    _Shape.count,
    (n) => [
      ...standardTestOverrides(
        workspace: FakeWorkspaceRepository.withWorkspace(),
      ),
      stockLowProvider.overrideWith(
        (ref, id) async => [
          for (var i = 0; i < n; i++)
            StockLowRow(
              pointId: 'point-$i',
              itemId: 'item-$i',
              itemName: 'Item $i',
              unit: 'pcs',
              siteId: 'site-1',
              siteCode: 'A',
              onHand: ExactQuantity.parse('1'),
              reorderPoint: ExactQuantity.parse('5'),
              outlook: StockOutlook(onOrder: ExactQuantity.zero, inDrafts: ExactQuantity.zero, promised: ExactQuantity.zero),
              since: _since(i),
            ),
        ],
      ),
    ],
  ),
  'stockCounts': _Fixture(
    _Shape.count,
    aged: false,
    (n) => [
      ...standardTestOverrides(
        workspace: FakeWorkspaceRepository.withWorkspace(),
      ),
      stockCountsProvider.overrideWith(
        (ref, id) async => [
          for (final (i, state) in [
            for (var i = 0; i < n; i++) StockCountState.recorded,
            // Decided already: not waiting.
            StockCountState.applied,
            StockCountState.rejected,
          ].indexed)
            StockCountRow(
              countId: 'count-$i',
              itemId: 'item-$i',
              locationId: 'place-1',
              observed: ExactQuantity.parse('4'),
              baseline: ExactQuantity.parse('5'),
              state: state,
              stale: false,
              authorMemberId: 'member-1',
            ),
        ],
      ),
    ],
  ),
  'stockCountTasks': _Fixture(
    _Shape.count,
    aged: false,
    (n) => [
      ...standardTestOverrides(
        workspace: FakeWorkspaceRepository.withWorkspace(),
      ),
      stockCountTasksProvider.overrideWith(
        (ref, id) async => [
          for (var i = 0; i < n; i++) _countTask('task-$i', daysAgo: i + 1),
          // Not yet due, and done already: neither waits.
          _countTask('task-later', daysAgo: -30),
          _countTask(
            'task-done',
            daysAgo: 9,
            state: CountTaskState.complete,
          ),
        ],
      ),
    ],
  ),
  'stockTransfers': _Fixture(
    _Shape.count,
    (n) => [
      ...standardTestOverrides(
        workspace: FakeWorkspaceRepository.withWorkspace(),
      ),
      openTransfersProvider.overrideWith(
        (ref, id) async => [
          for (var i = 0; i < n; i++)
            StockTransfer(
              id: 'transfer-$i',
              fromLocationId: 'place-1',
              fromCode: 'A',
              toLocationId: 'place-2',
              toCode: 'B',
              status: i.isEven ? 'loaded' : 'partly_received',
              loadedAt: _since(i),
              revision: 1,
              lines: const [],
            ),
        ],
      ),
    ],
  ),
  'rightsRequests': _Fixture(
    _Shape.count,
    (n) => [
      ...standardTestOverrides(
        workspace: FakeWorkspaceRepository.withWorkspace(),
      ),
      workspaceRightsRequestsProvider.overrideWith(
        (ref, id) async => [
          for (final (i, status) in [
            for (var i = 0; i < n; i++)
              if (i.isEven) 'received' else 'extended',
            // Answered: not waiting, though it is the oldest.
            'completed',
          ].indexed)
            RightsRequest(
              id: 'request-$i',
              workspaceId: 'ws-1',
              memberId: 'member-$i',
              kind: 'access',
              status: status,
              receivedAt: status == 'completed' ? _since(20) : _since(i),
              dueOn: _now.add(Duration(days: 30 - i)),
            ),
        ],
      ),
    ],
  ),
  // the sessions nobody is left to teach: due when the first starts, with no age of their own
  'whatsappLeavers': _Fixture(
    _Shape.perRecord,
    aged: false,
    (n) => [
      ...standardTestOverrides(workspace: FakeWorkspaceRepository.withWorkspace()),
      whatsappLeaversProvider.overrideWith(
        (ref, id) async => [for (var i = 0; i < n; i++) WhatsappLeaver(id: 'mark-$i', memberId: 'm-$i', group: 'Team')],
      ),
    ],
  ),
  // a message to a business on another server that did not arrive
  'otherServers': _otherServers(RemoteSide.buyer),
  'otherServerCustomers': _otherServers(RemoteSide.seller),
  'otherServerOrders': _otherServerOrders,
  'openSessions': _Fixture(
    _Shape.count,
    aged: false,
    (n) => [
      ...standardTestOverrides(workspace: FakeWorkspaceRepository.withWorkspace()),
      sessionsWithoutTeacherProvider.overrideWith(
        (ref, id) async => [
          for (var i = 0; i < n; i++)
            (
              absence: MemberAbsence(id: 'absence', memberId: 'm-2', state: AbsenceState.approved, startsAt: _now),
              session: TouchedSession(
                sessionId: 'session-$i',
                kind: TouchedKind.lesson,
                service: 'Yoga',
                startsAt: _now.add(Duration(days: 3 - i)),
                endsAt: _now.add(Duration(days: 3 - i, hours: 1)),
                practitionerId: 'p-2',
                teaches: true,
                otherTeacher: false,
                booked: 4,
              ),
            ),
        ],
      ),
    ],
  ),
  'linkRequests': _Fixture(
    _Shape.count,
    (n) => [
      ...standardTestOverrides(
        workspace: FakeWorkspaceRepository.withWorkspace(),
      ),
      // The things waiting are split over the two lists of the page, and
      // each list holds one already confirmed.
      askedBillingPartyLinksProvider.overrideWith(
        (ref, id) async => [
          for (final (i, state) in [
            for (var i = 0; i < n; i += 2) BillingPartyLinkState.requested,
            BillingPartyLinkState.confirmed,
          ].indexed)
            AskedBillingPartyLink(
              id: 'customer-link-$i',
              seller: 'Seller',
              customer: 'Customer $i',
              state: state,
              requestedAt: state == BillingPartyLinkState.requested
                  ? _since(2 * i)
                  : _since(20),
            ),
        ],
      ),
      askedPartyLinksProvider.overrideWith(
        (ref, id) async => [
          for (final (i, state) in [
            for (var i = 1; i < n; i += 2) BillingPartyLinkState.requested,
            BillingPartyLinkState.confirmed,
          ].indexed)
            AskedPartyLink(
              id: 'party-link-$i',
              kind: PartyLinkKind.teacher,
              host: 'Host',
              subject: 'Teacher $i',
              state: state,
              requestedAt: state == BillingPartyLinkState.requested
                  ? _since(2 * i + 1)
                  : _since(20),
            ),
        ],
      ),
    ],
  ),
  'assistantAccess': _Fixture(_Shape.single, aged: false, (n) {
    const scope = McpContextRef(
      installationId: 'install-1',
      account: 'user-1',
      workspaceId: 'ws-1',
    );
    return [
      ...standardTestOverrides(
        workspace: FakeWorkspaceRepository.withWorkspace(),
      ),
      currentMcpContextProvider.overrideWith((ref) async => scope),
      mcpAccessStatusProvider.overrideWith(
        (ref, context) async => McpAccessStatus(
          context: context,
          identity: McpIdentityState.verified,
          eligibility: McpEligibilityState.approved,
          exposure: McpExposureState.exposed,
          role: McpRoleState.allowed,
          consent: McpConsentState.current,
          backend: McpBackendState.available,
        ),
      ),
      // Ending within the warning days when it waits, far ahead when not.
      myDatabaseCapabilitiesProvider.overrideWith(
        (ref) async => DatabaseCapabilities(
          eligibility: McpEligibility.eligible,
          eligibleUntil: kTestNow.add(Duration(days: n > 0 ? 5 : 90)),
        ),
      ),
    ];
  }),
  // One question, asked of the owner of a business that has moved.
  for (final source in StoppedSource.values)
    source.name: _Fixture(
      _counted.containsKey(source) ? _Shape.count : _Shape.perRecord,
      (n) => standardTestOverrides(
        workspace: FakeWorkspaceRepository.withWorkspace(),
        stoppedOutside: _stoppedOutside(source, n),
      ),
    ),
  'refusedStatuses': _Fixture(
    _Shape.perRecord,
    (n) => standardTestOverrides(
      workspace: FakeWorkspaceRepository.withWorkspace(),
      instance: FakeInstanceRepository(state: const InstanceResponsibles(you: InstanceRole.delegate)),
      stoppedOutside: FakeStoppedOutside(
        now: () => _now,
        servers: [
          for (var i = 0; i < n; i++)
            RefusedStatuses(id: 'server-$i', server: 'https://partner-$i.example', count: 1, again: true, since: _since(i)),
        ],
      ),
    ),
  ),
  'oldRecords': _Fixture(
    _Shape.perRecord,
    most: 1,
    (n) => standardTestOverrides(
      workspace: FakeWorkspaceRepository.withWorkspace(),
      businessMove: FakeBusinessMoveRepository()
        ..gone = n == 0
            ? null
            : BusinessMoved(name: 'New server', address: 'https://new-server.example.com', country: 'DE', movedAt: _since(30)),
      oldRecords: FakeOldRecordsRepository(current: FakeOldRecordsRepository.asked(_since(0))),
    ),
  ),
  // The person's own work: a class place offered, held until a time to come.
  'placeOffers': _Fixture(_Shape.count, aged: false, (n) {
    final now = kTestNow;
    return [
      ...standardTestOverrides(
        workspace: FakeWorkspaceRepository.withWorkspace(),
      ),
      myMemberProvider.overrideWith((ref) async => _me),
      memberSessionBookingsProvider.overrideWith(
        (ref, key) async => [
          for (var i = 0; i < n; i++)
            MySessionBooking(
              id: 'offer-$i',
              sessionId: 'session-$i',
              state: SessionBookingState.offered,
              offeredUntil: now.add(Duration(hours: i + 1)),
            ),
          // An offer that lapsed and a place held are nothing to take.
          MySessionBooking(
            id: 'lapsed',
            sessionId: 'session-lapsed',
            state: SessionBookingState.offered,
            offeredUntil: now.subtract(const Duration(hours: 1)),
          ),
          const MySessionBooking(
            id: 'held',
            sessionId: 'session-held',
            state: SessionBookingState.booked,
          ),
        ],
      ),
    ];
  }),
  'lostBookings': _Fixture(
    _Shape.count,
    (n) => [
      ...standardTestOverrides(
        workspace: FakeWorkspaceRepository.withWorkspace(),
      ),
      unresolvedBookingIntentsProvider.overrideWith(
        (ref) async => [
          for (var i = 0; i < n; i++)
            BookingIntent(
              requestId: 'request-$i',
              scope: const BookingIntentScope(
                account: 'user-1',
                origin: 'https://test.local',
              ),
              workspaceId: 'ws-1',
              seatId: 'seat-$i',
              startsAt: _now.add(const Duration(days: 1)),
              endsAt: _now.add(const Duration(days: 1, hours: 2)),
              checkIn: false,
              schemaVersion: 1,
              createdAt: _since(i),
            ),
        ],
      ),
    ],
  ),
  'myDocuments': _Fixture(
    _Shape.count,
    (n) => [
      ...standardTestOverrides(
        workspace: FakeWorkspaceRepository.withWorkspace(),
      ),
      financeCurrentTargetProvider.overrideWithValue(_here),
      financeDevelopmentWorkspaceIdsProvider.overrideWithValue(const {}),
      financeOverviewProvider.overrideWith(
        () => _Finances(
          FinanceOverview(
            invoices: [
              for (var i = 0; i < n; i++) _document('doc-$i', issued: _since(i)),
              // Paid, a credit note, and another business's: none to pay here.
              _document('paid', issued: _since(30), state: FinanceState.paid),
              _document('credit', issued: _since(30), totalCents: -500),
              _document('elsewhere', issued: _since(30), workspaceId: 'ws-2'),
            ],
          ),
        ),
      ),
    ],
  ),
  'messageRequests': _Fixture(
    _Shape.count,
    aged: false,
    (n) => [
      ...standardTestOverrides(
        workspace: FakeWorkspaceRepository.withWorkspace(),
      ),
      messageRequestsProvider.overrideWith(
        (ref) async => [
          for (var i = 0; i < n; i++)
            MessageRequest(conversationId: 'conversation-$i', userId: 'u-$i'),
        ],
      ),
    ],
  ),
};

/// The member the tests' person is in the business.
const _me = Member(
  id: 'member-me',
  workspaceId: 'ws-1',
  userId: 'user-1',
  isAdmin: false,
  isOwner: false,
  status: MemberStatus.active,
);

/// The business the tests' documents of "here" belong to.
final _here = WorkspaceTarget.local(
  installationId: 'inst-test',
  workspaceId: 'ws-1',
);

/// A document of mine issued on [issued], to pay unless [state] says
/// otherwise; of this business unless [workspaceId] names another.
FinanceInvoice _document(
  String id, {
  required DateTime issued,
  FinanceState state = FinanceState.open,
  int totalCents = 1000,
  String workspaceId = 'ws-1',
}) => FinanceInvoice(
  id: id,
  installationId: 'inst-test',
  workspaceId: workspaceId,
  workspaceName: 'Space',
  number: id,
  issuedAt: issued,
  totalCents: totalCents,
  paidCents: state == FinanceState.paid ? totalCents : 0,
  currency: 'EUR',
  state: state,
  dueOn: issued.add(const Duration(days: 30)),
);

/// My finances as a fixed answer.
class _Finances extends FinanceOverviewComposer {
  _Finances(this.overview);

  final FinanceOverview overview;

  @override
  Future<FinanceOverview> build() async => overview;
}

/// An open cycle count task due [daysAgo] days before today (a negative
/// number: due later), on the day of the tests' clock.
CountTaskSummary _countTask(
  String id, {
  required int daysAgo,
  CountTaskState state = CountTaskState.open,
}) {
  final today = kTestNow;
  final due = DateTime(today.year, today.month, today.day - daysAgo);
  return CountTaskSummary(
    taskId: id,
    planId: 'plan-1',
    planName: 'Weekly',
    dueOn: due.toIso8601String().substring(0, 10),
    state: state,
    lines: 4,
    pending: 4,
  );
}

/// Every source the app registers, as the test helpers wire them.
List<AttentionSource> _registered() {
  // Read while the tests are declared, before any test runs.
  final container = ProviderContainer(overrides: standardTestOverrides());
  try {
    return container.read(attentionSourcesProvider);
  } finally {
    container.dispose();
  }
}

/// The lines [source] gives on What needs you, for a person with [features]
/// and [held], under [scope].
Future<List<Attention>> _linesOf(
  AttentionSource source,
  List<Override> scope, {
  required Set<WorkspaceFeature> features,
  required Set<WorkspacePermission> held,
}) async {
  final container = ProviderContainer(
    overrides: [
      ...scope,
      enabledFeaturesSyncProvider.overrideWithValue(features),
      myPermissionsProvider.overrideWithValue(held),
      testReadyWorkspaceContext(),
    ],
  );
  addTearDown(container.dispose);
  final keep = container.listen(attentionProvider, (_, _) {});
  addTearDown(keep.close);
  return [
    for (final line in await container.read(attentionProvider.future))
      if (line.source == source.id) line,
  ];
}

/// How many times [source]'s read is called when the composer asks it for a
/// person with [features] and [held].
Future<int> _readsOf(
  AttentionSource source,
  List<Override> scope, {
  required Set<WorkspaceFeature> features,
  required Set<WorkspacePermission> held,
}) async {
  var calls = 0;
  final counted = AttentionSource(
    id: source.id,
    feature: source.feature,
    permissions: source.permissions,
    lines: (ref) {
      calls++;
      return source.lines(ref);
    },
  );
  final probe = FutureProvider<List<Attention>>(
    (ref) => readAttentionSource(ref, counted, features, held),
  );
  final container = ProviderContainer(
    overrides: [...scope, testReadyWorkspaceContext()],
  );
  addTearDown(container.dispose);
  final keep = container.listen(probe, (_, _) {});
  addTearDown(keep.close);
  expect(await container.read(probe.future), isEmpty);
  return calls;
}

final _everything = WorkspaceFeature.values.toSet();
final _allRights = WorkspacePermission.values.toSet();

/// The everyday permissions every member is given, beside which a source's
/// own permissions are tried on its route.
final _everyday = {
  for (final p in WorkspacePermission.values)
    if (holdsOnlyEverydayPermissions({p})) p,
};

/// Records the refusals of the router's guards instead of saying them.
class _Refusals extends ClosedPageNotices {
  final held = <RouteRefusal>[];

  @override
  void hold(RouteRefusal reason, {WorkspaceFeature? feature}) {
    held.add(reason);
    super.hold(reason, feature: feature);
  }
}

/// Orders from customers on other servers that wait for an answer.
final _otherServerOrders = _Fixture(
  _Shape.perRecord,
  (n) => standardTestOverrides(
    workspace: FakeWorkspaceRepository.withWorkspace(),
    remoteOrders: FakeRemoteOrders(now: () => _now, orders: [
      for (var i = 0; i < n; i++)
        RemoteOrder(
          id: 'order-$i',
          side: RemoteSide.seller,
          state: RemoteOrderState.open,
          sentAt: _since(i),
          documentId: 'so-$i',
          business: 'Werkhof',
        ),
    ]),
  ),
);

/// Messages to businesses on other servers that did not arrive, on one [side].
_Fixture _otherServers(RemoteSide side) => _Fixture(
  _Shape.perRecord,
  (n) => standardTestOverrides(
    workspace: FakeWorkspaceRepository.withWorkspace(),
    remoteLinks: FakeRemoteLinks(now: () => _now, links: [
      for (var i = 0; i < n; i++)
        RemoteLink(
          id: 'link-$i',
          side: side,
          partyId: 'party-$i',
          state: RemoteLinkState.active,
          business: const OtherBusiness(server: 'https://werkhof.example'),
          attention: RemoteLinkTrouble.undelivered,
          attentionAt: _since(i),
        ),
    ]),
  ),
);

void main() {
  test('every registered source has a fixture, and every fixture a source', () {
    expect({for (final s in _registered()) s.id}, _fixtures.keys.toSet());
  });

  test('a change on another device reaches every source, or the source is named here as one without', () {
    final container = ProviderContainer(overrides: standardTestOverrides());
    addTearDown(container.dispose);
    // The app hears nothing when these change elsewhere, so the number in the menu is up to five minutes behind for
    // them. A new source belongs into _attentionTables (lib/app/attention_wiring.dart) when a table does report on it.
    expect(container.read(unheardSourcesProvider), {
      'settlementReviews',
      'linkedInvoices',
      'eInvoiceInbox',
      'accountingConnections',
      'stockCounts',
      'stockCountTasks',
      'stockTransfers',
      'rightsRequests',
      'whatsappLeavers',
      'otherServers',
      'otherServerCustomers',
      'otherServerOrders',
      'linkRequests',
      'supplierLinkLimits',
      'customerLinkLimits',
      'assistantAccess',
      'lostBookings',
      for (final s in StoppedSource.values) s.name,
      'refusedStatuses',
    });
  });

  for (final source in _registered()) {
    final fixture = _fixtures[source.id];
    if (fixture == null) continue;
    group('source ${source.id}', () {
      if (source.feature case final feature?) {
        test('its feature off: no line, and its read is not called', () async {
          final off = _everything.difference({feature});
          final scope = fixture.scope(fixture.n);
          expect(
            await _linesOf(source, scope, features: off, held: _allRights),
            isEmpty,
          );
          expect(
            await _readsOf(source, scope, features: off, held: _allRights),
            0,
          );
        });
      }

      for (final missing in source.permissions) {
        test(
          'without ${missing.name}: no line, and its read is not called',
          () async {
            final held = _allRights.difference({missing});
            final scope = fixture.scope(fixture.n);
            expect(
              await _linesOf(source, scope, features: _everything, held: held),
              isEmpty,
            );
            expect(
              await _readsOf(source, scope, features: _everything, held: held),
              0,
            );
          },
        );
      }

      test('nothing waiting: no line', () async {
        expect(
          await _linesOf(
            source,
            fixture.scope(0),
            features: _everything,
            held: _allRights,
          ),
          isEmpty,
        );
      });

      test(
        '${fixture.n} waiting: the work said once, with its oldest wait',
        () async {
          final n = fixture.n;
          final lines = await _linesOf(
            source,
            fixture.scope(n),
            features: _everything,
            held: _allRights,
          );
          expect(
            lines.map((l) => l.action),
            isNot(contains(AttentionAction.retryRead)),
            reason: 'the fixture must be readable',
          );
          switch (fixture.shape) {
            case _Shape.count:
              expect(lines, hasLength(1));
              expect(lines.single.count, n);
              expect(
                lines.single.waitingSince,
                fixture.aged ? _since(n - 1) : isNull,
              );
            case _Shape.perRecord:
              expect(lines, hasLength(n));
              expect(lines.map((l) => l.count), everyElement(1));
              expect(
                oldestOf(lines.map((l) => l.waitingSince)),
                fixture.aged ? _since(n - 1) : isNull,
              );
            case _Shape.single:
              expect(lines, hasLength(1));
              expect(lines.single.waitingSince, isNull);
          }
          expect(
            {for (final l in lines) l.id}.length,
            lines.length,
            reason: 'every line has an identity of its own',
          );
        },
      );

      testWidgets('its line opens a registered route its guard opens to the '
          'same person', (tester) async {
        final lines = await tester.runAsync(
          () => _linesOf(
            source,
            fixture.scope(fixture.n),
            features: _everything,
            held: _allRights,
          ),
        );
        final routes = {for (final l in lines!) attentionRoute(l)};
        expect(routes, isNotEmpty);
        for (final route in routes) {
          expect(
            matchRoute(Uri.parse(route).path),
            isNotNull,
            reason: '$route is not a registered route',
          );
          await _expectOpens(tester, route, source);
        }
      });
    });
  }

  test('a late check-in to decide is said as a decision, with no source of '
      'its own', () async {
    final events = _registered().firstWhere((s) => s.id == 'events');
    final lines = await _linesOf(
      events,
      [
        ...standardTestOverrides(
          workspace: FakeWorkspaceRepository.withWorkspace(),
        ),
        myPendingEventsProvider.overrideWith(
          (ref) async => [
            WorkspaceEvent(
              id: 'late-1',
              workspaceId: 'ws-1',
              type: EventType.sessionLateCheckIn,
              action: EventAction.created,
              actorMemberId: 'member-1',
              subjectMemberId: 'member-1',
              payload: const {},
              status: EventStatus.pending,
              createdAt: _since(0),
            ),
          ],
        ),
      ],
      features: _everything,
      held: _allRights,
    );
    expect(lines, hasLength(1));
    expect(lines.single.action, AttentionAction.decide);
    expect(lines.single.subject, EventType.sessionLateCheckIn.dbName);
  });

  test('one cycle count due opens that task, and the line is due on its '
      'day', () async {
    final tasks = _registered().firstWhere((s) => s.id == 'stockCountTasks');
    final lines = await _linesOf(
      tasks,
      [
        ...standardTestOverrides(
          workspace: FakeWorkspaceRepository.withWorkspace(),
        ),
        stockCountTasksProvider.overrideWith(
          (ref, id) async => [_countTask('task-1', daysAgo: 2)],
        ),
      ],
      features: _everything,
      held: _allRights,
    );
    final today = kTestNow;
    expect(lines.single.route, '/stock/cycle-counts/task-1');
    expect(
      lines.single.dueOn,
      DateTime(today.year, today.month, today.day - 2),
    );
  });

  // The person's own work, and who meets it. Each source is asked with its
  // work waiting, as a plain member (the everyday permissions only) and as an
  // administrator. The events' source is left aside: its read applies the
  // validation policy itself, which its own tests pin, so a fixture that
  // overrides the read says nothing about who it is for.
  const yours = {
    'placeOffers',
    'lostBookings',
    'myDocuments',
    'messageRequests',
    'assistantAccess',
  };

  test('a plain member meets only their own work, every part of it', () async {
    for (final source in _registered()) {
      // an operator of the server may be a plain member here; attention_stopped_outside_test.dart proves that nobody else is told
      if (source.id == 'events' || source.id == 'refusedStatuses') continue;
      final fixture = _fixtures[source.id]!;
      final lines = await _linesOf(
        source,
        fixture.scope(fixture.n),
        features: _everything,
        held: _everyday,
      );
      expect(
        lines.map((l) => l.kind),
        everyElement(AttentionKind.yours),
        reason: '${source.id} shows a plain member work that is not theirs',
      );
      expect(
        lines,
        yours.contains(source.id) ? isNotEmpty : isEmpty,
        reason: source.id,
      );
    }
  });

  test('an administrator meets their own work too', () async {
    final admin = {
      ...defaultPermissionsFor(PermissionRole.admin),
      ..._everyday,
    };
    for (final source in _registered()) {
      if (!yours.contains(source.id)) continue;
      final fixture = _fixtures[source.id]!;
      final lines = await _linesOf(
        source,
        fixture.scope(fixture.n),
        features: _everything,
        held: admin,
      );
      expect(lines, isNotEmpty, reason: source.id);
      expect(lines.map((l) => l.kind), everyElement(AttentionKind.yours));
    }
  });

  test('my documents are due on the earliest due day, so an overdue one '
      'puts the line first among my own', () async {
    final documents = _registered().firstWhere((s) => s.id == 'myDocuments');
    final lines = await _linesOf(
      documents,
      _fixtures['myDocuments']!.scope(3),
      features: _everything,
      held: _everyday,
    );
    // Document 2 was issued first, so its due day is the earliest.
    expect(lines.single.dueOn, _since(2).add(const Duration(days: 30)));
    // My finances, narrowed to this business.
    expect(
      Uri.parse(lines.single.route!).queryParameters['workspace'],
      'inst-test:ws-1',
    );
  });

  test('the class places offered are due when the first offer ends', () async {
    final offers = _registered().firstWhere((s) => s.id == 'placeOffers');
    final lines = await _linesOf(
      offers,
      _fixtures['placeOffers']!.scope(3),
      features: _everything,
      held: _everyday,
    );
    expect(lines.single.dueOn, kTestNow.add(const Duration(hours: 1)));
  });

  test('the personal data requests are due on the earliest answer owed', () async {
    final requests = _registered().firstWhere((s) => s.id == 'rightsRequests');
    final lines = await _linesOf(
      requests,
      _fixtures['rightsRequests']!.scope(3),
      features: _everything,
      held: _allRights,
    );
    // Request 2 is owed soonest: 30 - 2 days from now.
    expect(lines.single.dueOn, _now.add(const Duration(days: 28)));
  });
}

/// Opens [route] in the app for a member holding the everyday permissions
/// and [source]'s own, every feature on, and expects no guard to refuse it.
Future<void> _expectOpens(
  WidgetTester tester,
  String route,
  AttentionSource source,
) async {
  tester.view.physicalSize = const Size(1440, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final refusals = _Refusals();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(
          workspace: FakeWorkspaceRepository.withWorkspace(),
        ),
        enabledFeaturesSyncProvider.overrideWithValue(_everything),
        myPermissionsProvider.overrideWithValue({
          ..._everyday,
          ...source.permissions,
        }),
        closedPageNoticesProvider.overrideWithValue(refusals),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  refusals.held.clear();
  ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)))
      .read(routerProvider)
      .go(route);
  await tester.pumpAndSettle();
  expect(
    refusals.held,
    isEmpty,
    reason:
        '${source.id}: $route refused a person holding '
        '${source.permissions.map((p) => p.name)}',
  );
}
