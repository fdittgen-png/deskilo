// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Excel data export (#395): the workbook builder is pure — seed the
// domain objects, assert the tabs and the rows. Headers are STABLE
// ENGLISH identifiers by design (the XML-schema decision, not the bill
// PDF's): they get referenced by formulas and importers, so they must
// not rename themselves with the phone's language.

import 'package:deskilo/core/time/workspace_time.dart';
import 'package:deskilo/features/money/domain/payment_intent.dart';
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:deskilo/features/workspace/domain/workspace_excel.dart';
import 'package:deskilo/features/workspace/domain/workspace_export_sources.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_xlsx/deskilo_xlsx.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_floor_plan_repository.dart';
import '../../helpers/mock_providers.dart';

void main() {
  test('the workbook carries all eleven tabs with their headers and the '
      'seeded records land on the right ones', () async {
    final workspaceRepo = FakeWorkspaceRepository.withWorkspace();
    final workspace = workspaceRepo.workspaces.single;
    final plans = FakeFloorPlanRepository()..seedSmallPlan();
    final levels = await plans.fetchLevels('ws-1');
    final plan = await plans.fetchPlan(levels.first.id);
    final start = DateTime(kTestNow.year, kTestNow.month, kTestNow.day, 9);

    final ledger = [
      LedgerEntry(
        id: 'led-1',
        memberId: 'member-1',
        kind: LedgerKind.credit,
        category: LedgerCategory.payment,
        amountCents: 4250,
        description: 'bank transfer',
        period: kTestPeriod,
        createdAt: kTestNow,
      ),
      // A subscription charge: the first workbook never wrote charges;
      // the Ledger tab (#2860) carries every row.
      LedgerEntry(
        id: 'led-2',
        memberId: 'member-1',
        kind: LedgerKind.charge,
        category: LedgerCategory.subscription,
        amountCents: 20000,
        description: 'subscription',
        period: kTestPeriod,
        createdAt: kTestNow,
      ),
    ];
    final base = buildWorkspaceExcelExport(
      workspace: workspace,
      enabledFeatures: const {'moneyTab', 'dataExport'},
      levels: levels,
      plansByLevel: {levels.first.id: plan},
      people: (members: [workspaceRepo.myMember], profilesByUserId: const {}, paymentTermProfiles: const {}),
      bookings: (rentInvoices: const {'res-1': '2026-014'}, rows: [
        Reservation(
          id: 'res-1',
          workspaceId: 'ws-1',
          seatId: plan.seats.first.id,
          memberId: 'member-1',
          startsAt: start,
          endsAt: start.add(const Duration(hours: 4)),
          status: ReservationStatus.completed,
          checkedInAt: start,
          checkedOutAt: start.add(const Duration(hours: 4)),
        ),
      ]),
      ledger: ledger,
      pendingEvents: const [],
      paymentIntents: [
        PaymentIntent(
          id: 'pi-1',
          memberId: 'member-1',
          provider: 'paypal',
          orderId: 'ORDER-1',
          period: kTestPeriod,
          amountCents: 1000,
          status: 'captured',
          createdAt: kTestNow,
        ),
        // #3905 — a payment the provider reversed carries when and why.
        PaymentIntent(
          id: 'pi-2',
          memberId: 'member-1',
          provider: 'stripe',
          orderId: 'cs_2',
          period: kTestPeriod,
          amountCents: 1200,
          status: 'reversed',
          createdAt: kTestNow,
          reversedAt: kTestNow,
          reversalReason: 'charge.dispute.created 12.00 EUR',
        ),
      ],
      services: const [],
      invoices: const [],
      transmissionsByInvoice: const {},
    );
    final sheets = [
      ...base,
      ...buildWorkspaceExcelDetailSheets(WorkspaceExportDetails(
        workspace: workspace,
        levels: levels,
        plansByLevel: {levels.first.id: plan},
        memberName: const {'member-1': 'Me'},
        ledger: ledger,
        events: const [],
        decisions: const {},
        invoices: const [],
      )),
    ];

    expect(sheets.map((s) => s.name).toList(), [
      'Overview', 'Features', 'Levels', 'Desks', 'Seats', 'Users', 'Reservations',
      'Check-ins', 'Payments', 'Services', 'Service catalog', 'Invoices',
      'Offices', 'Ledger', 'Events', 'Decisions', 'Invoice lines',
    ]);

    Map<String, Object?> row(String tab, int index) {
      final sheet = sheets.singleWhere((s) => s.name == tab);
      return Map.fromIterables(
        sheet.rows.first.cast<String>(),
        sheet.rows[index],
      );
    }

    // The attended reservation appears on BOTH booking tabs, resolved to
    // the seat's name, with the presence duration derived.
    expect(row('Reservations', 1)['space'], plan.seats.first.name);
    expect(row('Reservations', 1)['invoice'], '2026-014'); // the invoice its rent stands on
    expect(row('Check-ins', 1)['minutes_present'], 240);

    // Money in MAJOR units so a column sums without scale-guessing.
    expect(row('Payments', 1)['state'], 'confirmed');
    expect((row('Payments', 1)['amount']! as XlsxAmount).value, 42.5);
    expect(row('Payments', 2)['state'], 'online (captured)');
    expect(row('Payments', 2)['provider'], 'paypal');
    expect(row('Payments', 2)['reversal_reason'], anyOf(isNull, ''));
    expect(row('Payments', 3)['state'], 'online (reversed)');
    expect(row('Payments', 3)['reversal_reason'], 'charge.dispute.created 12.00 EUR');
    expect(row('Payments', 3)['reversed_at'], isNotNull);

    // #2861 — the workspace is an Overview of fields, and every feature is
    // a row of the Features sheet, by process, with whether it is on.
    expect(row('Overview', 1), {'field': 'name', 'value': workspace.name});
    final features = sheets.singleWhere((s) => s.name == 'Features').rows;
    expect(
      features.where((r) => r[1] == 'moneyTab').single,
      ['billingPayments', 'moneyTab', true],
    );
    expect(features.where((r) => r[1] == 'invoicing').single[2], isFalse);

    // #2859 — a source the workbook declares whole writes every row it
    // was given; dropping rows from the builder fails here, not silently.
    int rowsOf(String tab, [bool Function(List<Object?> row)? where]) =>
        sheets
            .singleWhere((s) => s.name == tab)
            .rows
            .skip(1)
            .where(where ?? (_) => true)
            .length;
    final written = <String, (int, int)>{
      // #3852 — the paper joined the Overview's fields; #3470 the
      // accounting journals.
      'workspaces': (rowsOf('Overview'), 14),
      'levels': (rowsOf('Levels'), levels.length),
      'desks': (rowsOf('Desks'), plan.desks.length),
      'seats': (rowsOf('Seats'), plan.seats.length),
      'members': (rowsOf('Users'), 1),
      'reservations': (rowsOf('Reservations'), 1),
      'payment_intents':
          (rowsOf('Payments', (r) => '${r.first}'.startsWith('online')), 2),
      'ledger_entries': (rowsOf('Ledger'), ledger.length),
      'offices': (rowsOf('Offices'), plan.offices.length),
      'events': (rowsOf('Events'), 0),
      'event_decisions': (rowsOf('Decisions'), 0),
      'invoice_maturities': (rowsOf('Invoices'), 0),
      'services': (rowsOf('Service catalog'), 0),
      'invoices': (rowsOf('Invoices'), 0),
    };
    for (final source in workspaceExportSources) {
      // A table the server writes whole has no model-built sheet here.
      if (source.partial != null || source.everyColumn) continue;
      expect(written, contains(source.table),
          reason: '${source.table} is declared whole: count its rows here');
      final (actual, given) = written[source.table]!;
      expect(actual, given, reason: '${source.table} lost rows');
    }

    // The signed amounts of one member's ledger sum to their balance:
    // 200.00 owed, 42.50 paid.
    final signed = sheets
        .singleWhere((s) => s.name == 'Ledger')
        .rows
        .skip(1)
        .map((r) => (r[5]! as XlsxAmount).value)
        .fold(0.0, (a, b) => a + b);
    expect(signed, 157.5);
  });

  // #3989 — the Invoices sheet writes what each invoice froze at issue: its
  // document language, its format locale and its paper; empty for an invoice
  // issued before they were recorded.
  test('the Invoices sheet writes the language, the locale and the paper each '
      'invoice froze, empty before they were recorded', () {
    final workspace = FakeWorkspaceRepository.withWorkspace().workspaces.single;
    Invoice invoice(String id, {String? lang, String? locale, String? paper}) =>
        Invoice(
          id: id,
          workspaceId: 'ws-1',
          memberId: 'member-1',
          number: 'INV-$id',
          issuedAt: DateTime.utc(2026, 3, 31),
          period: '2026-03',
          title: 'March',
          lines: const [],
          totalCents: 12345,
          currency: 'EUR',
          memberName: 'Me',
          memberAddress: '',
          workspaceName: 'Space',
          workspaceAddress: '',
          issuerName: 'Ada',
          signature: 'x',
          documentLanguage: lang,
          formatLocale: locale,
          paper: paper,
        );
    final sheets = buildWorkspaceExcelExport(
      workspace: workspace,
      enabledFeatures: const {},
      levels: const [],
      plansByLevel: const {},
      people: (members: const [], profilesByUserId: const {}, paymentTermProfiles: const {}),
      bookings: (rows: const [], rentInvoices: const {}),
      ledger: const [],
      pendingEvents: const [],
      paymentIntents: const [],
      services: const [],
      invoices: [
        invoice('new', lang: 'de', locale: 'de_CH', paper: 'Letter'),
        invoice('old'),
      ],
      transmissionsByInvoice: const {},
    );
    final rows = sheets.singleWhere((s) => s.name == 'Invoices').rows;
    Map<String, Object?> row(int i) =>
        Map.fromIterables(rows.first.cast<String>(), rows[i]);
    expect(rows.first, containsAll(['document_language', 'format_locale', 'paper']));
    expect(
      [row(1)['document_language'], row(1)['format_locale'], row(1)['paper']],
      ['de', 'de_CH', 'Letter'],
    );
    expect(
      [row(2)['document_language'], row(2)['format_locale'], row(2)['paper']],
      [null, null, null],
      reason: 'issued before they were recorded: empty, not a guess',
    );
    // The amount keeps its currency beside it.
    expect(row(1)['currency'], 'EUR');
    expect((row(1)['total']! as XlsxAmount).value, 123.45);
  });

  test('#4522 — a member who names a payment-term profile carries its code, the identity a restore maps it by', () {
    final workspaceRepo = FakeWorkspaceRepository.withWorkspace();
    final member = workspaceRepo.myMember;
    List<String> usersOf(Map<String, String> profiles) {
      final rows = buildWorkspaceExcelExport(
        workspace: workspaceRepo.workspaces.single,
        enabledFeatures: const {},
        levels: const [],
        plansByLevel: const {},
        people: (members: [member], profilesByUserId: const {}, paymentTermProfiles: profiles),
        bookings: (rows: const [], rentInvoices: const {}),
        ledger: const [],
        pendingEvents: const [],
        paymentIntents: const [],
        services: const [],
        invoices: const [],
        transmissionsByInvoice: const {},
      ).singleWhere((s) => s.name == 'Users').rows;
      final row = Map.fromIterables(rows.first.cast<String>(), rows[1]);
      return [rows.first.contains('payment_term_profile').toString(), '${row['payment_term_profile']}'];
    }

    expect(usersOf({member.id: 'p_45eom'}), ['true', 'p_45eom']);
    expect(usersOf(const {}), ['true', 'null'], reason: 'a member on the business\'s default names none');
  });

  test('a customer\'s billing facts stand in the Users sheet, and one without them leaves the cells empty', () {
    final repo = FakeWorkspaceRepository.withWorkspace();
    final bare = repo.myMember;
    final full = bare.copyWith(
      id: 'member-full',
      defaultPaymentMethod: 'direct_debit',
      oneTime: true,
      customerCapacity: 'business',
      einvoiceEndpointId: '30326504500014',
      einvoiceEndpointScheme: '0225',
      vatCheck: (
        vatId: 'FR40303265045',
        status: 'valid',
        consultation: 'WAPIAAAAY',
        checkedAt: kTestNow,
        detail: 'answered',
      ),
    );
    final rows = buildWorkspaceExcelExport(
      workspace: repo.workspaces.single,
      enabledFeatures: const {},
      levels: const [],
      plansByLevel: const {},
      people: (members: [full, bare], profilesByUserId: const {}, paymentTermProfiles: const {}),
      bookings: (rows: const [], rentInvoices: const {}),
      ledger: const [],
      pendingEvents: const [],
      paymentIntents: const [],
      services: const [],
      invoices: const [],
      transmissionsByInvoice: const {},
    ).singleWhere((s) => s.name == 'Users').rows;
    const columns = [
      'default_payment_method', 'one_time', 'customer_capacity', 'einvoice_endpoint_id', 'einvoice_endpoint_scheme',
      'vies_vat_id', 'vies_status', 'vies_consultation', 'vies_checked_at', 'vies_detail',
    ];
    final header = rows.first.cast<String>();
    final first = header.indexOf(columns.first);
    expect(header.sublist(first, first + columns.length), columns);
    expect(header[first - 1], 'payment_term_profile', reason: 'they stand after the payment terms');
    List<Object?> cells(int row) => rows[row].sublist(first, first + columns.length);
    expect(cells(1), [
      'direct_debit', true, 'business', '30326504500014', '0225',
      'FR40303265045', 'valid', 'WAPIAAAAY', WorkspaceTime.wall(kTestNow), 'answered',
    ]);
    expect(cells(2), [null, false, null, null, null, null, null, null, null, null]);
    for (final r in rows) {
      expect(r, hasLength(header.length));
    }
  });
}
