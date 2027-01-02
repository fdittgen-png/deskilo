// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4178 (F4) -- the engagement screens as an issuer uses them, on a phone and on
// a desk: the list says where each service stands and is never an empty list when
// it could not be read; the engagement shows its history and what is billed and
// paid beside it; a step is the server's decision (a stale one is refused and the
// engagement read again, a lost answer is retried under the same request, a
// cancellation needs its reason); a direct engagement is committed from a form.
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/data/fake_customer_quotes.dart';
import 'package:deskilo/core/demo/data/fake_service_fulfilments.dart';
import 'package:deskilo/core/navigation/list_detail_route.dart';
import 'package:deskilo/core/ui/async_read_body.dart' show ReadFailureBanner;
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/service_fulfilment.dart';
import 'package:deskilo/features/money/domain/standalone_invoice.dart';
import 'package:deskilo/features/money/presentation/screens/customer_quote_screen.dart';
import 'package:deskilo/features/money/presentation/screens/service_fulfilment_screen.dart';
import 'package:deskilo/features/money/presentation/screens/service_fulfilments_screen.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/customer_quote_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart' show invoicesProvider;
import 'package:deskilo/features/money/providers/sales_list_providers.dart';
import 'package:deskilo/features/money/providers/service_fulfilment_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();
final _now = DateTime.utc(2026, 11, 21, 10);

const _lumi = BillingParty(
  subjectId: 'c-1',
  revision: 1,
  capacity: 'business',
  draft: BillingPartyDraft(
    company: 'Atelier Lumi',
    city: 'Pezenas',
    countryCode: 'FR',
  ),
);

CommercialDecimal _dec(String text) => parseCommercialDecimal(text).value!;

/// #4636 -- an invoice issued to [memberId] with one commercial line [lineId].
Invoice _issued(String id, {String memberId = 'c-1', String lineId = 'line-1', int total = 24000}) => Invoice(
  id: id,
  workspaceId: 'ws',
  memberId: memberId,
  number: 'F-$id',
  issuedAt: _now,
  title: 'Coaching',
  lines: [
    InvoiceLine(
      label: 'Coaching sessions',
      amountCents: total,
      commercial: CommercialLineV1(
        lineId: lineId,
        quantity: _dec('3'),
        unit: const CommercialUnit(code: 'session', label: 'session'),
        unitPrice: CommercialUnitPrice(amount: _dec('80'), currency: 'EUR', gross: false, baseQuantity: _dec('1')),
        supply: CommercialSupply.general,
        amounts: CommercialAmounts(currency: 'EUR', netMinor: total, taxMinor: 0, grossMinor: total),
      ),
    ),
  ],
  totalCents: total,
  currency: 'EUR',
  memberName: 'Atelier Lumi',
  memberAddress: '',
  workspaceName: '',
  workspaceAddress: '',
  issuerName: '',
  signature: '',
);

/// The fake repository a test can make fail, to stand for the server.
class _Repo extends FakeServiceFulfilmentRepository {
  _Repo({
    required super.workspaceId,
    required super.quotes,
    required super.hasCustomer,
    List<Invoice> issued = const [],
  }) : super(
         invoices: () => issued,
         matches: () => const {},
         actor: () => 'owner',
         clock: () => _now,
       );

  /// What the next step does instead of answering: a refusal, or nothing came back.
  Exception? failNext;

  /// The request identities steps were taken under, in order.
  final stepRequests = <String>[];

  /// #4636 -- what the next link does instead of answering: nothing came back.
  Exception? failNextLink;

  @override
  Future<ServiceFulfilment> linkInvoice(
    String workspaceId,
    String fulfilmentId, {
    required String invoiceId,
    required String lineId,
  }) async {
    final failure = failNextLink;
    if (failure != null) {
      failNextLink = null;
      throw failure;
    }
    return super.linkInvoice(workspaceId, fulfilmentId, invoiceId: invoiceId, lineId: lineId);
  }

  /// #4635 -- what the next direct engagement's caller hears after it was made: its answer is lost on the way back.
  Exception? loseNextDirect;

  @override
  Future<FulfilmentOpened> openDirect(
    String workspaceId, {
    required String requestId,
    required DirectEngagementInput input,
  }) async {
    final opened = await super.openDirect(workspaceId, requestId: requestId, input: input);
    final lost = loseNextDirect;
    if (lost != null) {
      loseNextDirect = null;
      throw lost;
    }
    return opened;
  }

  @override
  Future<ServiceFulfilment> transition(
    String workspaceId,
    String fulfilmentId, {
    required int expectedRevision,
    required FulfilmentState to,
    required String requestId,
    String reason = '',
  }) async {
    stepRequests.add(requestId);
    final failure = failNext;
    if (failure != null) {
      failNext = null;
      throw failure;
    }
    return super.transition(
      workspaceId,
      fulfilmentId,
      expectedRevision: expectedRevision,
      to: to,
      requestId: requestId,
      reason: reason,
    );
  }
}

class _Setup {
  _Setup(this.repo, this.workspaceId, this.quotes);

  final _Repo repo;
  final String workspaceId;
  final FakeCustomerQuoteRepository quotes;
}

Future<_Setup> _open(
  WidgetTester tester,
  Size size,
  String initial, {
  bool seeded = true,
  Set<WorkspacePermission>? permissions,
  bool acceptedQuote = false,
  bool archivedCustomer = false,
  bool noCustomer = false,
  List<Invoice> issued = const [],
  bool standaloneInvoicing = false,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final quotes = FakeCustomerQuoteRepository(clock: () => _now);
  final customers = FakeBillingCustomerRepository();
  final router = GoRouter(
    initialLocation: initial,
    routes: [
      GoRoute(
        path: '/money/engagements',
        builder: (_, _) => const ServiceFulfilmentsScreen(),
        routes: [
          // as the app's router: beside the list on a large window, a page
          // of its own below it
          GoRoute(
            path: ':id',
            pageBuilder: (context, s) => recordPage(
              context,
              s,
              (id) => ServiceFulfilmentScreen(fulfilmentId: id),
            ),
          ),
        ],
      ),
      GoRoute(path: '/invoicing/standalone/new', builder: (_, s) => Text('standalone ${s.uri.query}')),
      GoRoute(
        path: '/money/quotes/:id',
        builder: (_, s) => CustomerQuoteScreen(quoteId: s.pathParameters['id']!),
      ),
    ],
  );
  await pumpApp(
    tester,
    null,
    router: router,
    overrides: [
      ...standardTestOverrides(),
      customerQuoteRepositoryProvider.overrideWithValue(quotes),
      billingCustomerRepositoryProvider.overrideWithValue(customers),
      serviceFulfilmentRepositoryProvider.overrideWith((ref) {
        final workspaceId = ref.read(currentWorkspaceProvider).value!.id;
        return _Repo(
          workspaceId: workspaceId,
          quotes: quotes,
          hasCustomer: (id) => id == 'c-1',
          issued: issued,
        );
      }),
      invoicesProvider.overrideWith((ref) async => issued),
      enabledFeaturesSyncProvider.overrideWithValue({
        WorkspaceFeature.serviceFulfilment,
        if (standaloneInvoicing) WorkspaceFeature.standaloneInvoicing,
      }),
      myPermissionsProvider.overrideWithValue(
        permissions ??
            const {
              WorkspacePermission.issueInvoices,
              WorkspacePermission.viewFinances,
            },
      ),
    ],
  );
  await _settle(tester);
  final container = ProviderScope.containerOf(
    tester.element(find.byType(Scaffold).first),
  );
  final workspaceId = container.read(currentWorkspaceProvider).value!.id;
  if (!noCustomer) {
    customers.seed(
      workspaceId,
      archivedCustomer
          ? BillingParty(subjectId: _lumi.subjectId, revision: _lumi.revision, draft: _lumi.draft, capacity: _lumi.capacity, archived: true)
          : _lumi,
    );
  }
  container.invalidate(billingCustomersProvider(workspaceId));
  if (acceptedQuote) {
    quotes
      ..seedSent(
        workspaceId,
        subjectId: 'c-1',
        lines: const [
          StandaloneLine(
            description: 'Training',
            quantity: '1',
            unitCode: 'unit',
            unitLabel: 'day',
            unEceCode: 'DAY',
            unitPrice: '400',
          ),
        ],
        issuedOn: _now.subtract(const Duration(days: 2)),
        validUntil: _now.add(const Duration(days: 20)),
      )
      ..seedAccepted(
        workspaceId,
        0,
        decidedOn: _now.subtract(const Duration(days: 1)),
      );
    container.invalidate(customerQuotePagesProvider);
  }
  await _settle(tester);
  final read = container.read(serviceFulfilmentRepositoryProvider) as _Repo;
  if (seeded) {
    await read.openDirect(
      workspaceId,
      requestId: 'seed-1',
      input: const DirectEngagementInput(
        subjectId: 'c-1',
        description: 'Coaching',
        quantity: '3',
        unit: 'session',
      ),
    );
    container.invalidate(serviceFulfilmentsProvider(workspaceId));
    await _settle(tester);
  }
  return _Setup(read, workspaceId, quotes);
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _tap(WidgetTester tester, String key) async {
  final target = find.byKey(ValueKey(key));
  await tester.ensureVisible(target);
  await tester.tap(target);
  await _settle(tester);
}

/// The new engagement's form: the customer chosen, [description] and a quantity of two.
Future<void> _fillDirect(WidgetTester tester, String description) async {
  await tester.tap(find.byKey(const ValueKey('engagement-direct-customer')));
  await _settle(tester);
  await tester.tap(find.text('Atelier Lumi').last);
  await _settle(tester);
  await tester.enterText(find.byKey(const ValueKey('engagement-direct-description')), description);
  await tester.enterText(find.byKey(const ValueKey('engagement-direct-quantity')), '2');
}

void main() {
  for (final (name, size) in [
    ('phone', const Size(390, 844)),
    ('desk', const Size(1440, 900)),
  ]) {
    group('on a $name', () {
      testWidgets(
        'the list says where each service stands, for whom and where it came from',
        (tester) async {
          final s = await _open(tester, size, '/money/engagements');
          final id = (await s.repo.fulfilments(s.workspaceId)).single.id;

          // a card says it in two lines, a table row in a cell each
          final words = name == 'phone'
              ? [
                  '3 session · Coaching',
                  'Atelier Lumi · ${_en.engagementDirect}',
                ]
              : ['Coaching', '3 session', 'Atelier Lumi', _en.engagementDirect];
          for (final word in words) {
            expect(find.text(word), findsOneWidget);
          }
          expect(find.byKey(ValueKey('engagement-state-$id')), findsOneWidget);
          expect(find.text(_en.engagementStateOrdered), findsOneWidget);
          expect(find.byKey(const ValueKey('engagement-new')), findsOneWidget);
        },
      );

      testWidgets(
        'with nothing it says so, and a person who may not issue has no New door',
        (tester) async {
          await _open(
            tester,
            size,
            '/money/engagements',
            seeded: false,
            permissions: const {WorkspacePermission.viewFinances},
          );

          expect(
            find.byKey(const ValueKey('engagements-empty')),
            findsOneWidget,
          );
          expect(find.byKey(const ValueKey('engagement-new')), findsNothing);
        },
      );

      // #4628 -- with no customer, New engagement says so and leads to the customers; no empty sheet
      testWidgets('New engagement without any customer says so and opens no sheet', (tester) async {
        await _open(tester, size, '/money/engagements', seeded: false, noCustomer: true);
        await _tap(tester, 'engagement-new');
        expect(find.text(_en.engagementsNoCustomer), findsOneWidget);
        expect(find.byKey(const ValueKey('engagement-direct-customer')), findsNothing);
      });

      testWidgets('an engagement is committed from the form and then listed', (
        tester,
      ) async {
        final s = await _open(
          tester,
          size,
          '/money/engagements',
          seeded: false,
        );
        await _tap(tester, 'engagement-new');
        await tester.tap(
          find.byKey(const ValueKey('engagement-direct-customer')),
        );
        await _settle(tester);
        await tester.tap(find.text('Atelier Lumi').last);
        await _settle(tester);
        await tester.enterText(
          find.byKey(const ValueKey('engagement-direct-description')),
          'Workshop',
        );
        await tester.enterText(
          find.byKey(const ValueKey('engagement-direct-quantity')),
          '2',
        );
        // #4471 -- the unit is picked from the business's units, never typed
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('engagement-direct-unit')),
            matching: find.byType(TextField),
          ),
          findsNothing,
        );
        await tester.tap(find.byKey(const ValueKey('engagement-direct-unit')));
        await _settle(tester);
        await tester.tap(find.text('kg').last);
        await _settle(tester);
        await _tap(tester, 'engagement-direct-save');

        final all = await s.repo.fulfilments(s.workspaceId);
        expect(all.single.scope.description, 'Workshop');
        expect(all.single.scope.quantity, '2');
        expect(all.single.scope.unit, 'kg');
        // #4638 -- the engagement just added is the one on screen
        expect(
          tester.widget<Text>(find.byKey(const ValueKey('engagement-title'))).data,
          '2 kg · Workshop',
        );
      });

      testWidgets(
        'a mistake in the form is shown under its field and nothing is committed',
        (tester) async {
          final s = await _open(
            tester,
            size,
            '/money/engagements',
            seeded: false,
          );
          await _tap(tester, 'engagement-new');
          await tester.enterText(
            find.byKey(const ValueKey('engagement-direct-quantity')),
            'abc',
          );
          await _tap(tester, 'engagement-direct-save');

          expect(await s.repo.fulfilments(s.workspaceId), isEmpty);
          // #4638 -- each field its own sentence
          expect(find.text(_en.engagementDescriptionMissing), findsOneWidget);
          expect(find.text(_en.engagementQuantityMissing), findsOneWidget);
        },
      );

      testWidgets(
        'the engagement is followed to done, its history growing and the books untouched',
        (tester) async {
          final s = await _open(tester, size, '/money/engagements');
          final id = (await s.repo.fulfilments(s.workspaceId)).single.id;
          await tester.tap(find.byKey(ValueKey('engagement-row-$id')));
          await _settle(tester);

          expect(
            find.byKey(const ValueKey('engagement-title')),
            findsOneWidget,
          );
          expect(
            find.byKey(const ValueKey('engagement-no-invoice')),
            findsOneWidget,
          );
          await _tap(tester, 'engagement-step-started');
          expect(
            find.byKey(const ValueKey('engagement-state')),
            findsOneWidget,
          );
          expect(find.text(_en.engagementStateStarted), findsWidgets);
          expect(find.text(_en.engagementSaidStarted), findsOneWidget, reason: '#4638 -- the step is said');
          await _tap(tester, 'engagement-step-done');

          final e = await s.repo.fulfilment(s.workspaceId, id);
          expect(e.state, FulfilmentState.done);
          expect(e.history.map((h) => h.to), [
            FulfilmentState.ordered,
            FulfilmentState.started,
            FulfilmentState.done,
          ]);
          expect(
            find.byKey(const ValueKey('engagement-step-started')),
            findsNothing,
            reason: 'nothing leaves done',
          );
          expect(
            find.byKey(const ValueKey('engagement-step-row-3')),
            findsOneWidget,
          );
        },
      );

      testWidgets(
        'a stale step is refused and the engagement is read again; a lost answer is retried under the same request',
        (tester) async {
          final s = await _open(tester, size, '/money/engagements');
          final id = (await s.repo.fulfilments(s.workspaceId)).single.id;
          await tester.tap(find.byKey(ValueKey('engagement-row-$id')));
          await _settle(tester);

          s.repo.failNext = const FulfilmentRefusal(
            FulfilmentRefusalKind.stale,
            detail: '2',
          );
          await _tap(tester, 'engagement-step-started');
          expect(find.text(_en.engagementRefusedStale), findsOneWidget);
          expect(
            (await s.repo.fulfilment(s.workspaceId, id)).state,
            FulfilmentState.ordered,
            reason: 'a refused step wrote nothing',
          );

          s.repo.failNext = Exception('the connection is lost');
          await _tap(tester, 'engagement-step-started');
          expect(find.text(_en.engagementUnreached), findsOneWidget);
          await _tap(tester, 'engagement-step-started');

          final last3 = s.repo.stepRequests.reversed.take(2).toList();
          expect(
            last3[0],
            last3[1],
            reason: 'the retry after a lost answer keeps its request identity',
          );
          expect(
            (await s.repo.fulfilment(s.workspaceId, id)).state,
            FulfilmentState.started,
          );
        },
      );

      testWidgets(
        'a cancellation asks for its reason and keeps it in the history',
        (tester) async {
          final s = await _open(tester, size, '/money/engagements');
          final id = (await s.repo.fulfilments(s.workspaceId)).single.id;
          await tester.tap(find.byKey(ValueKey('engagement-row-$id')));
          await _settle(tester);

          await _tap(tester, 'engagement-step-cancelled');
          await _tap(tester, 'engagement-cancel-confirm');
          expect(
            find.text(_en.engagementCancelReasonMissing),
            findsOneWidget,
            reason: 'no reason: nothing is sent',
          );
          expect(
            (await s.repo.fulfilment(s.workspaceId, id)).state,
            FulfilmentState.ordered,
          );
          // #4637 -- the question stays open with its message under the field
          expect(find.byKey(const ValueKey('engagement-cancel-reason')), findsOneWidget);

          await tester.enterText(
            find.byKey(const ValueKey('engagement-cancel-reason')),
            'the customer withdrew',
          );
          await _tap(tester, 'engagement-cancel-confirm');

          final e = await s.repo.fulfilment(s.workspaceId, id);
          expect(e.state, FulfilmentState.cancelled);
          expect(e.history.last.reason, 'the customer withdrew');
          expect(find.text(_en.engagementStateCancelled), findsWidgets);
        },
      );

      testWidgets(
        'a person who may only read sees the engagement and no step',
        (tester) async {
          final s = await _open(
            tester,
            size,
            '/money/engagements',
            permissions: const {WorkspacePermission.viewFinances},
          );
          final id = (await s.repo.fulfilments(s.workspaceId)).single.id;
          await tester.tap(find.byKey(ValueKey('engagement-row-$id')));
          await _settle(tester);

          expect(
            find.byKey(const ValueKey('engagement-title')),
            findsOneWidget,
          );
          expect(
            find.byKey(const ValueKey('engagement-step-started')),
            findsNothing,
          );
        },
      );
    });
  }

  // #4628 -- a business that is not read is said with Try again, never a blank page under the bar
  testWidgets('the engagements of a business that is not read show the failure, not a blank page', (tester) async {
    await pumpApp(
      tester,
      const ServiceFulfilmentsScreen(),
      overrides: [
        ...standardTestOverrides(),
        currentWorkspaceProvider.overrideWith((ref) async => throw StateError('no business')),
        enabledFeaturesSyncProvider.overrideWithValue({WorkspaceFeature.standaloneInvoicing, WorkspaceFeature.serviceFulfilment}),
      ],
    );
    await _settle(tester);
    expect(find.byType(ReadFailureBanner), findsOneWidget);
  });

  // #4642 -- an archived customer is offered for nothing new
  testWidgets('a business whose only customer is archived is told to add one', (tester) async {
    await _open(tester, const Size(1440, 900), '/money/engagements', seeded: false, archivedCustomer: true);
    await _tap(tester, 'engagement-new');
    expect(find.text(_en.engagementsNoCustomer), findsOneWidget);
    expect(find.byKey(const ValueKey('engagement-direct-save')), findsNothing);
  });

  // #4636 -- where an engagement comes from opens
  testWidgets('an engagement opened from a quote opens that quote', (tester) async {
    final s = await _open(tester, const Size(1440, 900), '/money/engagements', seeded: false, acceptedQuote: true);
    final q = (await s.quotes.quotes(s.workspaceId)).single;
    final opened = await s.repo.openFromLine(
      s.workspaceId,
      requestId: 'from-quote',
      kind: CommercialSourceKind.quote,
      id: q.id,
      lineId: q.current!.lines.first.lineId!,
    );
    GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/money/engagements/${opened.fulfilment.id}');
    await _settle(tester);

    await _tap(tester, 'engagement-quote-${q.id}');
    expect(find.byType(CustomerQuoteScreen), findsOneWidget);
  });

  // #4636 -- a direct engagement is invoiced from its page, or linked to the invoice line that billed it
  group('the invoice of a direct engagement', () {
    Future<_Setup> openSeeded(WidgetTester tester, {List<Invoice> issued = const [], bool standalone = false}) async {
      final s = await _open(tester, const Size(1440, 900), '/money/engagements', issued: issued, standaloneInvoicing: standalone);
      final id = (await s.repo.fulfilments(s.workspaceId)).single.id;
      GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/money/engagements/$id');
      await _settle(tester);
      return s;
    }

    testWidgets('the line picked is linked and the engagement is billed on it', (tester) async {
      await openSeeded(tester, issued: [_issued('inv-1'), _issued('inv-2', memberId: 'c-2')]);
      expect(find.byKey(const ValueKey('engagement-no-invoice')), findsOneWidget);

      await _tap(tester, 'engagement-link-invoice');
      expect(find.byKey(const ValueKey('engagement-link-inv-2-line-1')), findsNothing, reason: 'another customer\'s invoice');
      await _tap(tester, 'engagement-link-inv-1-line-1');

      expect(find.byKey(const ValueKey('engagement-invoice-inv-1')), findsOneWidget);
      expect(find.text(_en.engagementSaidLinked), findsOneWidget);
    });

    testWidgets('a line another engagement holds is refused in words, and nothing is linked', (tester) async {
      final s = await openSeeded(tester, issued: [_issued('inv-1')]);
      final other = await s.repo.openDirect(
        s.workspaceId,
        requestId: 'seed-2',
        input: const DirectEngagementInput(subjectId: 'c-1', description: 'Audit', quantity: '1', unit: 'day'),
      );
      await s.repo.linkInvoice(s.workspaceId, other.fulfilment.id, invoiceId: 'inv-1', lineId: 'line-1');

      await _tap(tester, 'engagement-link-invoice');
      await _tap(tester, 'engagement-link-inv-1-line-1');

      expect(find.text(_en.engagementRefusedState), findsOneWidget);
      expect(find.byKey(const ValueKey('engagement-invoice-inv-1')), findsNothing);
    });

    testWidgets('a link whose answer never came is said, and asked again it is made once', (tester) async {
      final s = await openSeeded(tester, issued: [_issued('inv-1')]);
      s.repo.failNextLink = Exception('no connection');

      await _tap(tester, 'engagement-link-invoice');
      await _tap(tester, 'engagement-link-inv-1-line-1');
      expect(find.text(_en.engagementUnreached), findsOneWidget);

      await _tap(tester, 'engagement-link-invoice');
      await _tap(tester, 'engagement-link-inv-1-line-1');
      expect(find.byKey(const ValueKey('engagement-invoice-inv-1')), findsOneWidget);
    });

    testWidgets('with no invoice line to link the question says so', (tester) async {
      await openSeeded(tester, issued: [_issued('inv-9', memberId: 'c-2')]);
      await _tap(tester, 'engagement-link-invoice');
      expect(find.byKey(const ValueKey('engagement-link-none')), findsOneWidget);
      await _tap(tester, 'engagement-link-dismiss');
      expect(find.byKey(const ValueKey('engagement-no-invoice')), findsOneWidget);
    });

    testWidgets('Invoice it opens the standalone invoice of this engagement, only with standalone invoicing on', (tester) async {
      await openSeeded(tester);
      expect(find.byKey(const ValueKey('engagement-invoice-it')), findsNothing);
    });

    testWidgets('Invoice it names the engagement to the standalone invoice', (tester) async {
      final s = await openSeeded(tester, standalone: true);
      final id = (await s.repo.fulfilments(s.workspaceId)).single.id;
      await _tap(tester, 'engagement-invoice-it');
      expect(find.text('standalone engagement=$id'), findsOneWidget);
    });
  });

  // #4634 -- a choice the form needs shows its problem under it
  testWidgets('saved without a customer, the customer field says what is missing', (tester) async {
    final s = await _open(tester, const Size(1440, 900), '/money/engagements', seeded: false);
    await _tap(tester, 'engagement-new');
    await tester.enterText(find.byKey(const ValueKey('engagement-direct-description')), 'Workshop');
    await _tap(tester, 'engagement-direct-save');

    InputDecorator customer() => tester.widget<InputDecorator>(
      find.descendant(of: find.byKey(const ValueKey('engagement-direct-customer')), matching: find.byType(InputDecorator)),
    );
    expect(customer().decoration.errorText, _en.quoteChooseCustomer);
    expect(await s.repo.fulfilments(s.workspaceId), isEmpty, reason: 'nothing is sent');

    await tester.tap(find.byKey(const ValueKey('engagement-direct-customer')));
    await _settle(tester);
    await tester.tap(find.text('Atelier Lumi').last);
    await _settle(tester);
    expect(customer().decoration.errorText, isNull, reason: 'a chosen customer clears it');
  });

  // #4635 -- the request identity follows what the form asks
  group('after an answer that never came', () {
    testWidgets('the same content saved again is the one engagement it made', (tester) async {
      final s = await _open(tester, const Size(1440, 900), '/money/engagements', seeded: false);
      await _tap(tester, 'engagement-new');
      await _fillDirect(tester, 'Workshop');
      s.repo.loseNextDirect = Exception('the connection is lost');
      await _tap(tester, 'engagement-direct-save');
      expect(find.text(_en.engagementUnreached), findsOneWidget);

      await _tap(tester, 'engagement-direct-save');

      expect((await s.repo.fulfilments(s.workspaceId)).map((e) => e.scope.description), ['Workshop']);
      expect(find.byKey(const ValueKey('engagement-direct-save')), findsNothing, reason: 'the sheet is done');
    });

    testWidgets('corrected content is a new request and is accepted', (tester) async {
      final s = await _open(tester, const Size(1440, 900), '/money/engagements', seeded: false);
      await _tap(tester, 'engagement-new');
      await _fillDirect(tester, 'Workshop');
      s.repo.loseNextDirect = Exception('the connection is lost');
      await _tap(tester, 'engagement-direct-save');

      await tester.enterText(find.byKey(const ValueKey('engagement-direct-description')), 'Workshop, two days');
      await _tap(tester, 'engagement-direct-save');

      expect(find.text(_en.engagementRefusedReused), findsNothing);
      expect(
        (await s.repo.fulfilments(s.workspaceId)).map((e) => e.scope.description),
        unorderedEquals(['Workshop', 'Workshop, two days']),
      );
      expect(find.byKey(const ValueKey('engagement-direct-save')), findsNothing);
    });
  });
}
