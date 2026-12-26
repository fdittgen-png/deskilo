// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The hire of a room finished by whoever issues invoices, in the details of the reservation: they choose the customer who
// pays, with neither the services nor the finances in their hands, and make the invoice at once. Asked twice, or after a lost
// answer, there is still one invoice; what holds it back is said. Nothing of it is shown without that right. With it and no
// other they find the room on the page of the rooms reserved, read no more than the invoice names, and change nothing. On a
// phone (390) and at the desk (1440).
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/shell/shell_drawer.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/seed/demo_pass_invoice.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/core/time/workspace_calendar.dart' show workspaceLocationOf;
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/space_rental.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_resources.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_room_hire.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_room_reservations.dart';
import 'package:deskilo/features/sessions/domain/session_resources.dart';
import 'package:deskilo/features/sessions/domain/session_room_hire.dart';
import 'package:deskilo/features/sessions/domain/session_room_reservations.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;
import 'package:timezone/timezone.dart' as tz;

import '../../helpers/menu_groups.dart';
import '../../helpers/mock_providers.dart';

/// Emil rents the room and issues the invoices of the business: of its reservations he opens his own.
const RoomCaller _emil = (manages: false, reserves: true, practitionerId: 'emil');

/// Ada manages the services: she opens every reservation.
const RoomCaller _ada = (manages: true, reserves: false, practitionerId: null);

/// Ines issues the invoices: she neither practises nor manages the services.
const RoomCaller _ines = (manages: false, reserves: false, practitionerId: null);

const _invoices = {WorkspacePermission.issueInvoices};
const _manages = {WorkspacePermission.viewRoster, WorkspacePermission.manageServices};

/// Emil's hire goes on the invoices of Brandt Yoga.
const _linked = {'emil': 'c-yoga'};

/// Every feature but the mode for filming, which shows invented names for the customers.
final _features = WorkspaceFeature.values.toSet()..remove(WorkspaceFeature.recordingPrivacy);

final _berlin = workspaceLocationOf('Europe/Berlin');

/// The day [days] from today at [hour] on the business's clock.
DateTime _day(int days, int hour) {
  final today = tz.TZDateTime.from(kTestNow, _berlin);
  return tz.TZDateTime(_berlin, today.year, today.month, today.day + days, hour);
}

/// A business whose Treatment room Emil had for three hours at 18.00, [days] from today.
class _Business {
  _Business(this.caller, {int days = -1, int hour = 9, bool finance = false, Map<String, String> customers = const {}})
    : startsAt = _day(days, hour),
      store = RoomHireStore(customers: customers) {
    store.prices['r'] = [
      RoomHireTerms(
        unit: PriceUnit.hour,
        mode: PriceLineMode.perUnit,
        units: 3,
        unitPriceMinor: 1800,
        amountMinor: 5400,
        currency: 'EUR',
        cancelUntil: startsAt,
        lateSharePercent: 50,
      ),
    ];
    port = InMemorySessionRoomHire(
      reservations: InMemorySessionRoomReservations(
        rooms: (_) async => const [SessionRoom(id: 't', name: 'Treatment room', kind: 'Treatment')],
        practitioners: (_) async => {'emil': 'Emil Brandt'},
        caller: (_) => caller,
        now: () => kTestNow,
        wall: (at) => tz.TZDateTime.from(at, _berlin),
        rules: (_) => const RoomReserveRules(ownWork: true),
        seed: (_) => [
          (
            workspaceId: 'ws-1',
            roomId: 't',
            details: RoomHoldDetails(
              reservationId: 'r',
              state: RoomReservationState.reserved,
              purpose: RoomPurpose.ownWork,
              startsAt: startsAt,
              endsAt: startsAt.add(const Duration(hours: 3)),
              practitionerId: 'emil',
              practitioner: 'Emil Brandt',
              note: 'Private',
            ),
          ),
        ],
      ),
      store: store,
      caller: (_) => caller,
      finance: (_) => finance,
      lines: (_) async => const [],
      rules: (_) => (currency: currency, lateSharePercent: 50, cancelHours: 0, location: _berlin, hasService: hasService),
      now: () => kTestNow,
      bills: (_) => bills,
      issue: (ws, {required memberId, required roomId, required terms, required charge, required requestId}) async {
        requests.add(requestId);
        if (lacks case final facts?) {
          throw PostgrestException(message: 'invoice_essentials_missing', code: DkCode.dki01, details: facts);
        }
        await gate?.future;
        final issued = await issueDemoInvoiceLine(money, ws,
            requestId: requestId,
            memberId: memberId,
            line: (description: 'Room hire', minor: charge.amountMinor, currency: charge.currency, serviceId: null));
        if (losesAnswer) {
          losesAnswer = false;
          throw TimeoutException('the answer never came');
        }
        return issued;
      },
    );
  }

  final money = DemoMoney(clock: () => kTestNow)..invoices.clear();

  /// The request ids sent, whether the next answer is lost, what the invoice itself lacks, and what an answer waits for.
  final requests = <String>[];
  bool losesAnswer = false;
  String? lacks;
  Completer<void>? gate;

  /// Whether the caller issues the invoices, as the page's own rights say.
  bool bills = false;

  final RoomCaller caller;
  final DateTime startsAt;
  final RoomHireStore store;
  late final InMemorySessionRoomHire port;

  /// What the business invoices in now, and whether it has chosen the service room hire is invoiced as.
  String currency = 'EUR';
  bool hasService = true;
}

Finder _key(String k) => find.byKey(ValueKey(k));

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// The app of [business] open before whoever holds [permissions]. Every function is on, unless a [workspace] brings its own.
Future<void> _start(WidgetTester tester, _Business business, Size size, Set<WorkspacePermission> permissions,
    {FakeWorkspaceRepository? workspace}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  business.bills = permissions.contains(WorkspacePermission.issueInvoices);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      ...standardTestOverrides(
        workspace: workspace ?? _withInvoices(invoices: true),
        money: business.money,
        sessionRoomReservations: business.port,
        sessionResources: InMemorySessionResources(offered: (_, _) async => true, practitioners: const {
          'ws-1': [SessionPractitioner(id: 'emil', displayName: 'Emil Brandt')],
        }),
      ),
      billingCustomerRepositoryProvider.overrideWithValue(FakeBillingCustomerRepository()
        ..seed('ws-1', const BillingParty(subjectId: 'c-yoga', revision: 1, draft: BillingPartyDraft(company: 'Brandt Yoga')))),
      if (workspace == null) enabledFeaturesSyncProvider.overrideWithValue(_features),
      // like every member they may book a place, so the app opens on the plan, where the menu is
      myPermissionsProvider.overrideWithValue({WorkspacePermission.makeReservations, ...permissions}),
      // a phone's browser: the menu is the drawer
      webShellProvider.overrideWithValue(true),
    ],
    child: const DeskiloApp(),
  ));
  await tester.pumpAndSettle();
}

/// The reservation of [business] open before whoever holds [permissions]: Emil on his own page, Ada on the roster.
Future<void> _open(WidgetTester tester, _Business business, Size size, Set<WorkspacePermission> permissions,
    {FakeWorkspaceRepository? workspace}) async {
  await _start(tester, business, size, permissions, workspace: workspace);
  final own = business.caller.practitionerId != null;
  final day = business.startsAt.toIso8601String().substring(0, 10);
  unawaited(GoRouter.of(tester.element(find.byType(Scaffold).first))
      .push(own ? Routes.sessionMyRoomsOn('r', business.startsAt) : '${Routes.sessionRoster}?day=$day'));
  await tester.pumpAndSettle();
  if (!own) await _tap(tester, find.textContaining('Treatment room ·'));
  expect(_key('room-hold-sheet'), findsOneWidget);
}

/// A business with every function, and the invoices to customers [invoices].
FakeWorkspaceRepository _withInvoices({required bool invoices}) => FakeWorkspaceRepository.withWorkspace(
  featureFlags: {for (final f in _features) f.dbKey: true, WorkspaceFeature.standaloneInvoicing.dbKey: invoices},
);

/// The page of the rooms reserved on the day of [business], reached from the menu.
Future<void> _findRooms(WidgetTester tester, _Business business) async {
  // the drawer on a phone, the sidebar at the desk
  if (find.byTooltip('Open navigation menu') case final menu when menu.evaluate().isNotEmpty) await _tap(tester, menu.first);
  final scrollable = find.descendant(of: _key('shell-drawer'), matching: find.byType(Scrollable));
  if (scrollable.evaluate().isNotEmpty) await tester.scrollUntilVisible(menuGroup('studio'), 80, scrollable: scrollable.first);
  await openMenuGroup(tester, 'studio');
  await _tap(tester, _key('drawer-session-my-rooms'));
  final at = tz.TZDateTime.from(business.startsAt, _berlin);
  final day = _key('calendar-week-${at.year}-${at.month}-${at.day}');
  if (day.evaluate().isEmpty) await _tap(tester, _key('my-rooms-week-before'));
  await _tap(tester, day);
}

void main() {
  for (final size in const [Size(390, 844), Size(1440, 1000)]) {
    group('at ${size.width.toInt()}', () {
      testWidgets('who only issues invoices finds the hired room and invoices it, from the menu to the number', (tester) async {
        final business = _Business(_ines);
        await _start(tester, business, size, _invoices);
        await _findRooms(tester, business);
        expect(find.text('Rooms reserved'), findsWidgets);
        expect(_key('room-reserve-open'), findsNothing);
        expect(_key('my-rooms-none'), findsNothing);
        await _tap(tester, find.text('Treatment room · Emil Brandt'));
        expect(find.textContaining('Private'), findsNothing);
        await _tap(tester, _key('room-hire-customer-choose'));
        await _tap(tester, _key('room-hire-customer-field'));
        await _tap(tester, _key('room-hire-customer-c-yoga').last);
        await _tap(tester, _key('room-hire-customer-save'));
        await _tap(tester, _key('room-hold-invoice-now'));
        final invoice = business.money.invoices.single;
        expect((invoice.memberId, invoice.totalCents), ('c-yoga', 5400));
        expect(find.text('On invoice ${invoice.number}'), findsOneWidget);
        // opened again it is on an invoice, and none is offered
        Navigator.of(tester.element(_key('room-hold-sheet'))).pop();
        await tester.pumpAndSettle();
        await _tap(tester, find.text('Treatment room · Emil Brandt'));
        expect(_key('room-hold-invoiced'), findsOneWidget);
        expect(_key('room-hold-invoice-now'), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('who only issues invoices changes nothing about a room still to be used', (tester) async {
        final business = _Business(_ines, days: 0, hour: 22, customers: _linked);
        await _start(tester, business, size, _invoices);
        await _findRooms(tester, business);
        await _tap(tester, find.text('Treatment room · Emil Brandt'));
        expect(_key('room-hire-customer-emil'), findsOneWidget);
        for (final offered in const ['room-hold-invoice-now', 'room-hold-invoiced', 'room-hold-move', 'room-hold-cancel']) {
          expect(_key(offered), findsNothing, reason: offered);
        }
      });

      testWidgets('a room that costs nothing is only taken for who issues invoices', (tester) async {
        final business = _Business(_ines, customers: _linked);
        business.store.prices.clear();
        await _start(tester, business, size, _invoices);
        await _findRooms(tester, business);
        expect(find.text('Treatment room · Taken'), findsOneWidget);
        expect(find.textContaining('Emil'), findsNothing);
        await _tap(tester, find.text('Treatment room · Taken'));
        expect(_key('room-hold-sheet'), findsNothing);
      });

      testWidgets('who issues invoices and nothing else chooses who pays, in the reservation', (tester) async {
        final business = _Business(_emil);
        await _open(tester, business, size, _invoices);
        expect(find.textContaining('No customer yet'), findsOneWidget);
        await _tap(tester, _key('room-hire-customer-choose'));
        await _tap(tester, _key('room-hire-customer-field'));
        await _tap(tester, _key('room-hire-customer-c-yoga').last);
        await _tap(tester, _key('room-hire-customer-save'));
        expect(business.store.customers, {'emil': 'c-yoga'});
        expect(tester.widget<Text>(_key('room-hire-customer-state')).data, 'Brandt Yoga');
        expect(tester.takeException(), isNull);
      });

      for (final finance in const [true, false]) {
        testWidgets('invoiced now, the number stands there and opens the invoice, finances read: $finance', (tester) async {
          final business = _Business(_ada, finance: finance, customers: _linked);
          await _open(tester, business, size,
              {..._manages, ..._invoices, if (finance) WorkspacePermission.viewFinances});
          await _tap(tester, _key('room-hold-invoice-now'));
          final invoice = business.money.invoices.single;
          expect((invoice.memberId, invoice.totalCents), ('c-yoga', 5400));
          expect(find.text('On invoice ${invoice.number}'), findsOneWidget);
          expect(_key('room-hold-invoice-now'), findsNothing);
          await _tap(tester, _key('room-hold-invoice-open'));
          expect(_key('room-hold-sheet'), findsNothing);
          final router = GoRouter.of(tester.element(find.byType(Scaffold).last));
          expect(router.state.uri.path, Routes.invoice(invoice.id));
          expect(tester.takeException(), isNull);
        });
      }

      testWidgets('a second tap while it is made sends nothing more', (tester) async {
        final business = _Business(_emil, customers: _linked)..gate = Completer<void>();
        await _open(tester, business, size, _invoices);
        await tester.ensureVisible(_key('room-hold-invoice-now'));
        await tester.pumpAndSettle();
        await tester.tap(_key('room-hold-invoice-now'));
        await tester.pump();
        await tester.tap(_key('room-hold-invoice-now'));
        await tester.pump();
        business.gate!.complete();
        await tester.pumpAndSettle();
        expect(business.requests, hasLength(1));
        expect(business.money.invoices, hasLength(1));
      });

      testWidgets('a lost answer is looked for, and asking again makes no second invoice', (tester) async {
        final business = _Business(_emil, customers: _linked)..losesAnswer = true;
        await _open(tester, business, size, _invoices);
        await _tap(tester, _key('room-hold-invoice-now'));
        // left without looking: the way back is the same request
        await _tap(tester, _key('invoice-action-unknown-close'));
        expect(find.textContaining('never made twice'), findsOneWidget);
        business.losesAnswer = true;
        await _tap(tester, _key('room-hold-invoice-now'));
        expect(business.requests.toSet(), hasLength(1));
        await _tap(tester, _key('invoice-action-check-again'));
        expect(business.money.invoices, hasLength(1));
        expect(find.text('On invoice ${business.money.invoices.single.number}'), findsOneWidget);
        expect(_key('room-hold-invoice-now'), findsNothing);
      });

      testWidgets('what holds the invoice back is said, and once put right it is made', (tester) async {
        final business = _Business(_emil);
        await _open(tester, business, size, _invoices);
        Future<void> says(String words) async {
          await _tap(tester, _key('room-hold-invoice-now'));
          expect(tester.widget<Text>(_key('room-hold-invoice-problem')).data, contains(words));
          expect(business.money.invoices, isEmpty);
        }

        await says('Choose the customer above');
        business.store.customers.addAll(_linked);
        business.currency = 'GBP';
        await says('Set the currency of the business back');
        business
          ..currency = 'EUR'
          ..hasService = false;
        await says('Room hire: service on the invoice');
        business
          ..hasService = true
          ..lacks = 'due_on';
        await says('the due date');
        business.lacks = null;
        await _tap(tester, _key('room-hold-invoice-now'));
        expect(business.money.invoices, hasLength(1));
      });

      testWidgets('with the invoices to customers off the button says so, and invoices after switching them on', (tester) async {
        final business = _Business(_emil, customers: _linked);
        final workspace = _withInvoices(invoices: false);
        await _open(tester, business, size, {..._invoices, WorkspacePermission.manageConfiguration}, workspace: workspace);
        expect(find.text('Needs Standalone invoices, which is switched off.'), findsOneWidget);
        expect(tester.widget<ButtonStyleButton>(_key('room-hold-invoice-now')).enabled, isFalse);
        await _tap(tester, _key('feature-needed-switch-on-standaloneInvoicing'));
        expect(workspace.flagWrites.single, {'standaloneInvoicing': true});
        await _tap(tester, _key('room-hold-invoice-now'));
        expect(business.money.invoices, hasLength(1));
        expect(tester.takeException(), isNull);
      });

      testWidgets('invoices to customers switched off meanwhile: the sentence comes instead of an error', (tester) async {
        final business = _Business(_emil, customers: _linked)..lacks = 'invoice_feature_disabled';
        final workspace = _withInvoices(invoices: true);
        await _open(tester, business, size, _invoices, workspace: workspace);
        await workspace.setFeatureFlags('ws-1', {'standaloneInvoicing': false});
        await _tap(tester, _key('room-hold-invoice-now'));
        expect(find.textContaining('The owner of the business can switch it on'), findsOneWidget);
        expect(_key('room-hold-invoice-problem'), findsNothing);
        expect(_key('feature-needed-switch-on-standaloneInvoicing'), findsNothing);
        expect(business.money.invoices, isEmpty);
      });

      testWidgets('before the room was used there is no invoice to make', (tester) async {
        await _open(tester, _Business(_emil, days: 1, customers: _linked), size, _invoices);
        expect(_key('room-hire-customer-emil'), findsOneWidget);
        expect(_key('room-hold-invoice-now'), findsNothing);
      });

      testWidgets('without the right nothing of the invoice is offered', (tester) async {
        await _open(tester, _Business(_ada, finance: true), size, {..._manages, WorkspacePermission.viewFinances});
        expect(find.textContaining('Price: €54.00'), findsOneWidget);
        expect(_key('room-hire-customer-emil'), findsNothing);
        expect(_key('room-hold-invoice-now'), findsNothing);
      });
    });
  }
}
