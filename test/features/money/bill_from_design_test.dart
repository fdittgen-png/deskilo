// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The month's bill prints from the design of the statement: whichever design prints it, it names every service, day
// package and payment, says what the member really paid, and its rows add up to the balance.
import 'dart:typed_data';

import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/files/file_saver.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/money/domain/bill_sections.dart';
import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:deskilo/features/money/domain/invoice_report.dart';
import 'package:deskilo/features/money/domain/statement.dart';
import 'package:deskilo/features/money/presentation/report_layout_defaults.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import '../../helpers/bill_report.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pdf_text.dart';
import '../../helpers/real_async.dart';
import '../../helpers/screens/money_screen.dart' show pumpMoney;

final _l10n = AppLocalizationsEn();

/// July: 150.00 for the subscription, 14.00 extra, supplements of 9.00, 6.00, 5.00 and 4.00, coffee for 3.00 and a day
/// package for 45.00; 150.00 was paid. The server takes the services and the package off the payment: 102.00.
const _statement = Statement(
  period: '2026-07',
  subscriptionPct: 50,
  feeCents: 15000,
  includedHalfDays: 22,
  openDays: 22,
  usedHalfDays: 24,
  extraHalfDays: 2,
  overageCents: 1400,
  accessorySupplementCents: 900,
  levelSupplementCents: 600,
  officeSupplementCents: 500,
  deskSupplementCents: 400,
  creditsCents: 10200,
  balanceCents: -8600,
);

/// One entry of the member's account in July.
LedgerEntry _entry(String id, LedgerCategory category, String description, int cents, {String? onInvoice}) =>
    LedgerEntry(
      id: id,
      memberId: 'member-1',
      kind: category == LedgerCategory.payment ? LedgerKind.credit : LedgerKind.charge,
      category: category,
      amountCents: cents,
      description: description,
      period: '2026-07',
      createdAt: DateTime.utc(2026, 7, 5),
      ownInvoiceNumber: onInvoice,
    );

/// What the member's account holds in July.
final _ledger = [
  _entry('s1', LedgerCategory.service, 'Coffee ×2', 300),
  _entry('p1', LedgerCategory.package, 'Five half-days', 4500),
  _entry('c1', LedgerCategory.payment, 'Bank transfer', 15000),
];

/// The same groups the screen shows, with printing that awaits validation and a room invoiced on its own.
final _sections = BillSections(
  serviceEntries: [_ledger[0]],
  packageEntries: [_ledger[1]],
  openPositions: [
    OpenPosition(WorkspaceEvent(
      id: 'e1',
      workspaceId: 'ws-1',
      type: EventType.serviceCharge,
      action: EventAction.submitted,
      actorMemberId: 'member-1',
      subjectMemberId: 'member-1',
      payload: const {'name': 'Printing', 'quantity': 4, 'amount_cents': 80, 'period': '2026-07'},
      status: EventStatus.pending,
      createdAt: DateTime.utc(2026, 7, 6),
    )),
  ],
  creditEntries: [_ledger[2]],
  invoicedEntries: [_entry('r1', LedgerCategory.service, 'Meeting room', 2500, onInvoice: 'INV-7')],
);

/// What a design of the statement reads for July.
Map<String, Object?> _data() => billDataOf(_statement, sections: _sections, timezone: 'UTC');

/// The cents an amount like '−1,234.50' or '€150.00' stands for.
int _cents(String amount) {
  final cents = int.parse(amount.replaceAll(RegExp('[^0-9]'), ''));
  return amount.startsWith(RegExp('[−-]')) ? -cents : cents;
}

void main() {
  setUpAll(() => initializeDateFormatting('en'));

  test('the shipped design prints every row of the bill, in the order of the screen', () {
    expect(billRowsOf(billReportOf(_data())), [
      'Subscription July 50% | −€150.00',
      '> 24 of 22 half-days billed (22 days open)',
      '2 extra half-days | −€14.00',
      'Accessory supplements | −€9.00',
      'Level reservations | −€6.00',
      'Office reservations | −€5.00',
      'Desk reservations | −€4.00',
      '## Consumed services',
      'Coffee ×2 | −€3.00',
      'Services total | −€3.00',
      '## Day packages',
      'Five half-days | −€45.00',
      '## Open positions',
      '> pending validation',
      'Printing ×4 | −€0.80',
      '## Payments & credits',
      'Bank transfer (Jul 5, 2026) | +€150.00',
      '---',
      'Balance | Outstanding | -€86.00',
      '## Invoiced separately',
      'Meeting room · On invoice INV-7 | €25.00',
    ]);
  });

  test('a month without entries names no empty section', () {
    final rows = billRowsOf(billReportOf(billDataOf(_statement.copyWith(creditsCents: 0))));
    expect(rows.where((row) => row.startsWith('##')), isEmpty);
    expect(rows.last, startsWith('Balance'));
  });

  test('page 2 says whose bill it is, and the bill prints in every language', () async {
    await initializeDateFormatting();
    for (final locale in AppLocalizations.supportedLocales) {
      final l10n = lookupAppLocalizations(locale);
      final data = billDataOf(_statement, sections: _sections, timezone: 'UTC', l10n: l10n);
      final report = billReportOf({
        ...data,
        'services': [for (var i = 0; i < 80; i++) {'label': 'Coffee $i', 'amount': '−€3.00'}],
      }, l10n: l10n);
      final pages = pdfPageLines(await billPdfOf(report));
      expect(pages.length, greaterThan(1));
      expect(pages[1], contains('Space — ${l10n.billPdfTitle} — Member — July 2026'), reason: '$locale');
      expect(pages.join(' '), allOf(contains('€'), contains('−'), contains('Bank transfer')), reason: '$locale');
    }
  });

  // 2026-12-31 20:00 UTC is 1 January 2027 in Auckland and still 31 December 2026 in Los Angeles; the zone of the
  // device decides neither.
  test('a payment is dated on the calendar of the business, by the UTC date when its zone is not known', () {
    String dated(String? timezone) => billRowsOf(billReportOf(billDataOf(
          _statement,
          timezone: timezone,
          sections: BillSections(
            serviceEntries: const [],
            packageEntries: const [],
            openPositions: const [],
            creditEntries: [_ledger[2].copyWith(occurredOn: DateTime.utc(2026, 12, 31, 20))],
          ),
        ))).singleWhere((row) => row.startsWith('Bank transfer'));
    expect(dated('Pacific/Auckland'), contains('Jan 1, 2027'));
    expect(dated('America/Los_Angeles'), contains('Dec 31, 2026'));
    expect(dated(null), contains('Dec 31, 2026'));
  });

  test('the rows of the bill add up to its balance', () {
    final data = _data();
    final charges = [for (final line in data['lines']! as List<Map<String, Object?>>) _cents('${line['signed']}')];
    expect(charges.fold(0, (sum, cents) => sum + cents), _statement.balanceCents);
  });

  test('a design made before says what the member paid, and its rows add up to the balance', () {
    final report = renderReportBands(
      bands: const ReportBands(
        body: '{% for line in lines %}{{ line.label }} | {% if line.negative %}-{% endif %}{{ line.amount }}\n{% endfor %}'
            'All charges | {{ charges }}\nPaid | {{ payments }}\nTotal | {{ total }}',
      ),
      data: _data(),
    )!;
    final rows = [for (final row in report.body.whereType<ReportTableRow>()) (row.cells.first, _cents(row.cells.last))];
    int amountOf(String label) => rows.singleWhere((r) => r.$1 == label).$2;
    expect(amountOf('Paid'), 15000, reason: 'the transfer of 150.00, no service taken off');
    expect(amountOf(_l10n.billServices), 300);
    expect(amountOf(_l10n.billPackages), 4500);
    expect(amountOf('All charges') - amountOf('Paid'), amountOf('Total'));
    final lines = rows.take(rows.length - 3);
    expect(lines.fold(0, (sum, row) => sum + row.$2), amountOf('Total'));
  });

  test('the standard letter names every service, package and payment', () {
    final xml = resolveLayoutXmlFor(
      template: InvoicePdfTemplate.empty, kindId: 'statement', letterStandard: true, l10n: _l10n)!;
    for (final list in ['services', 'packages', 'open_positions', 'payments_credits', 'invoiced_separately']) {
      expect(xml, contains('in $list %}'));
    }
  });

  for (final design in ['the shipped design', 'the standard letter', 'an own design']) {
    testWidgets('the member exports the bill: $design says each service, package and payment', (tester) async {
      Uint8List? saved;
      final workspace = FakeWorkspaceRepository.withWorkspace();
      final business = workspace.workspaces.first;
      workspace.workspaces[0] = business.copyWith(featureFlags: {
        ...business.featureFlags,
        'letterStandard': design == 'the standard letter',
        'reportLayouts': design == 'the standard letter',
        'invoicePdfTemplate': true,
      });
      final money = DemoMoney()
        ..statement = _statement.copyWith(period: kTestPeriod)
        ..ledger.addAll([for (final entry in _ledger) entry.copyWith(period: kTestPeriod)]);
      if (design == 'an own design') {
        await money.reportTemplates.setInvoicePdfTemplate(
          business.id,
          const InvoicePdfTemplate(
            statement: ReportBands(
              header: '# MYDESIGN {{ member }}',
              body: '{% for line in lines %}{{ line.label }} | {{ line.amount }}\n{% endfor %}Paid | {{ payments }}',
            ),
          ),
        );
      }
      Future<String?> save({required Uint8List bytes, required String fileName}) async {
        saved = bytes;
        return '/local/$fileName';
      }

      await pumpMoney(tester, money: money, workspace: workspace, extraOverrides: [
        fileSaverProvider.overrideWithValue(save),
        typedFileSaverProvider.overrideWithValue(typedSaverOf(save)),
      ]);
      await tester.tap(find.byIcon(Icons.picture_as_pdf_outlined));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('bill-export-download')));
      await untilRealAndPumped(tester, () => saved != null, what: 'the bill');
      await tester.pumpAndSettle();

      final words = pdfPageLines(saved!).join(' ');
      expect(words, contains('150.00'), reason: words);
      expect(words, isNot(contains('102.00')), reason: 'the payments are not less for what was consumed');
      if (design == 'an own design') {
        expect(words, contains('MYDESIGN'));
        expect(words, allOf(contains(_l10n.billServices), contains(_l10n.billPackages), contains('45.00')));
      } else {
        expect(words, allOf(contains('Coffee'), contains('Five half-days'), contains('Bank transfer')));
      }
    });
  }
}
