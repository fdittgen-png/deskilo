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
import 'package:deskilo/app/route_access.dart';
import 'package:deskilo/app/route_classes.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/demo/data/local_setup_repository.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/events/providers/event_providers.dart';
import 'package:deskilo/features/money/domain/accounting_connection.dart';
import 'package:deskilo/features/money/domain/accounting_target.dart';
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:deskilo/features/money/domain/bank/bank_statement.dart';
import 'package:deskilo/features/money/domain/einvoice_inbox.dart';
import 'package:deskilo/features/money/domain/payment_intent.dart';
import 'package:deskilo/features/money/domain/purchase_approval_reads.dart';
import 'package:deskilo/features/money/domain/settlement_fetch.dart';
import 'package:deskilo/features/money/providers/accounting_connection_providers.dart';
import 'package:deskilo/features/money/providers/bank_statement_providers.dart'
    show bankStatementsProvider;
import 'package:deskilo/features/money/providers/einvoice_inbox_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/purchase_approval_provider.dart';
import 'package:deskilo/features/money/providers/settlement_review_providers.dart';
import 'package:deskilo/features/money/providers/vat_declaration_providers.dart';
import 'package:deskilo/features/workspace/domain/attention.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/setup_status.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/presentation/screens/attention_screen.dart';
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
  const _Fixture(this.shape, this.scope, {this.aged = true});

  final _Shape shape;

  /// The overrides under which [n] things wait (none for 0).
  final List<Override> Function(int n) scope;

  /// Whether the work has a known age: then the line's age is the oldest
  /// wait, else it prints none.
  final bool aged;

  /// How many things wait in the "waiting" case.
  int get n => shape == _Shape.single ? 1 : 3;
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
    (n) => standardTestOverrides(
      workspace: FakeWorkspaceRepository.withWorkspace(),
      localSetup: FakeLocalSetupRepository(
        status: SetupStatus.fromJson({
          'steps': [
            for (final (i, step) in const ['basics', 'roles', 'invite'].indexed)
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
              'required': 3,
              'ready': 3 - n,
              'reached': n == 0,
            },
          ],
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
              ),
          ],
          open: const <OpenInvoiceEntry>[],
          unchecked: const <String>{},
        ),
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
  'eInvoiceInbox': _Fixture(
    _Shape.count,
    aged: false,
    (n) => [
      ...standardTestOverrides(
        workspace: FakeWorkspaceRepository.withWorkspace(),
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
};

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
  void hold(RouteRefusal reason) {
    held.add(reason);
    super.hold(reason);
  }
}

void main() {
  test('every registered source has a fixture, and every fixture a source', () {
    expect({for (final s in _registered()) s.id}, _fixtures.keys.toSet());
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
