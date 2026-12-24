// SPDX-License-Identifier: AGPL-3.0-or-later
//
// VAT declarations (#534/0107): the rate catalogue covers the governed
// territories, the aggregation matches the invoices' own vatSplit, the
// official-box mapping (CA3/UStVA/generic), the XML export, and the
// screen's prepare → PDF/XML → mark-filed lifecycle. #2357: the figures
// are the server's (the fake computes them with the Dart twin), nothing
// transmits a return, and filing needs the authority's receipt.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/time/workspace_time.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/domain/billing_rules.dart';
import 'package:deskilo/features/money/domain/einvoice_gateway.dart';
import 'package:deskilo/features/money/domain/vat_catalogue.dart';
import 'package:deskilo/features/money/domain/vat_declaration_build.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_vat_declaration/deskilo_vat_declaration.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';

Invoice _invoice(
  String id,
  DateTime issuedAt,
  List<InvoiceLine> lines, {
  DateTime? voidedAt,
}) =>
    Invoice(
      id: id,
      workspaceId: 'ws-1',
      memberId: 'member-1',
      number: 'INV-$id',
      issuedAt: issuedAt,
      // #2355 — the service month is the issue month: a German space
      // declares the month the service was performed.
      period: '${issuedAt.year}-${issuedAt.month.toString().padLeft(2, '0')}',
      title: 'Invoice $id',
      lines: lines,
      totalCents: lines.fold(0, (sum, l) => sum + l.amountCents),
      currency: 'EUR',
      memberName: 'Flo',
      memberAddress: '',
      workspaceName: 'pezenas1',
      workspaceAddress: '',
      issuerName: 'Flo',
      signature: 'sig',
      voidedAt: voidedAt,
    );

// #2357 — a correction of a filed return, on its own line.
const _correction = VatDeclarationLine(
  percent: 20,
  category: 'S',
  grossCents: -2400,
  netCents: -2000,
  vatCents: -400,
  invoiceCount: 1,
  corrects: 'sep',
);

void main() {
  group('vat catalogue (#534)', () {
    test('covers every EU member state, CH, NO and CA', () {
      const eu = [
        'AT', 'BE', 'BG', 'HR', 'CY', 'CZ', 'DK', 'EE', 'FI', 'FR', //
        'DE', 'GR', 'HU', 'IE', 'IT', 'LV', 'LT', 'LU', 'MT', 'NL', //
        'PL', 'PT', 'RO', 'SK', 'SI', 'ES', 'SE',
      ];
      for (final code in [...eu, 'CH', 'NO', 'CA']) {
        expect(vatCatalogueFor(code), isNotEmpty, reason: code);
        expect(vatCatalogueFor(code).first.isDefault, isTrue,
            reason: code);
      }
      // The US deliberately has NO preset (no federal VAT) — a note
      // explains instead.
      expect(vatCatalogueFor('US'), isEmpty);
      expect(vatCatalogueNote('US'), isNotNull);
      expect(vatCatalogueNote('CA'), isNotNull);
    });

    test('pins the 2026 standard rates that recently moved', () {
      double standard(String code) => vatCatalogueFor(code).first.percent;
      expect(standard('EE'), 24); // 22 → 24
      expect(standard('FI'), 25.5); // 24 → 25.5
      expect(standard('RO'), 21); // 19 → 21
      expect(standard('SK'), 23); // 20 → 23
      expect(standard('CH'), 8.1);
      expect(standard('NO'), 25);
      // Switzerland's accommodation special rate exists.
      expect(vatCatalogueFor('CH').any((r) => r.percent == 3.8), isTrue);
    });
  });

  group('declaration aggregation (#534)', () {
    test('matches vatSplit per line, filters period, skips voided', () {
      final august = DateTime(2026, 8, 5);
      final invoices = [
        // Two lines at 20 %: 120.00 gross → net 100.00, VAT 20.00 each.
        _invoice('a', august, const [
          InvoiceLine(label: 'Desk', amountCents: 12000, vatPercent: 20),
          InvoiceLine(label: 'Meeting', amountCents: 12000, vatPercent: 20),
        ]),
        // One at 5.5 %: 105.50 gross → net 100.00, VAT 5.50.
        _invoice('b', DateTime(2026, 8, 20), const [
          InvoiceLine(label: 'Book', amountCents: 10550, vatPercent: 5.5),
        ]),
        // Voided — never counted.
        _invoice('v', august, const [
          InvoiceLine(label: 'Wrong', amountCents: 99900, vatPercent: 20),
        ], voidedAt: DateTime(2026, 8, 6)),
        // Outside the period.
        _invoice('c', DateTime(2026, 7, 30), const [
          InvoiceLine(label: 'July', amountCents: 12000, vatPercent: 20),
        ]),
      ];
      final lines = computeVatDeclarationLines(
          invoices, DateTime(2026, 8), DateTime(2026, 8, 31), dayOf: WorkspaceTime.dateOf, reference: ActiveTaxReference.current);
      expect(lines, hasLength(2));
      final at20 = lines.singleWhere((l) => l.percent == 20);
      expect(at20.grossCents, 24000);
      expect(at20.netCents, 20000);
      expect(at20.vatCents, 4000);
      expect(at20.invoiceCount, 1);
      final at55 = lines.singleWhere((l) => l.percent == 5.5);
      expect(at55.netCents, 10000);
      expect(at55.vatCents, 550);
    });

    test('maps onto the official boxes — FR CA3 and DE UStVA', () {
      const lines = [
        VatDeclarationLine(
            percent: 20,
            grossCents: 24000,
            netCents: 20000,
            vatCents: 4000,
            invoiceCount: 2),
        VatDeclarationLine(
            percent: 5.5,
            grossCents: 10550,
            netCents: 10000,
            vatCents: 550,
            invoiceCount: 1),
      ];
      final fr = vatFormBoxes('FR', lines, reference: ActiveTaxReference.current);
      expect(fr.singleWhere((b) => b.code == '08').vatCents, 4000);
      // #2357 — 3310-CA3-SD: 09 is the 5,5 % rate, 9B the 10 % rate.
      expect(fr.singleWhere((b) => b.code == '09').netCents, 10000);
      expect(fr.where((b) => b.code == '9B'), isEmpty);
      final ten = vatFormBoxes('FR', const [
        VatDeclarationLine(
            percent: 10,
            grossCents: 11000,
            netCents: 10000,
            vatCents: 1000,
            invoiceCount: 1),
      ], reference: ActiveTaxReference.current);
      expect(ten.where((b) => b.code == '9B'), hasLength(1));
      expect(ten.where((b) => b.code == '09'), isEmpty);

      const german = [
        VatDeclarationLine(
            percent: 19,
            grossCents: 11900,
            netCents: 10000,
            vatCents: 1900,
            invoiceCount: 1),
      ];
      final de = vatFormBoxes('DE', german, reference: ActiveTaxReference.current);
      expect(de.singleWhere((b) => b.code == 'Kz 81').netCents, 10000);

      // Anywhere else: generic per-rate boxes.
      final generic = vatFormBoxes('NO', lines, reference: ActiveTaxReference.current);
      expect(generic, hasLength(2));
    });

    test('the XML export carries seller, rates and boxes', () {
      final declaration = VatDeclaration(
        id: 'd1',
        workspaceId: 'ws-1',
        periodStart: DateTime(2026, 8),
        periodEnd: DateTime(2026, 8, 31),
        status: 'draft',
        lines: const [
          VatDeclarationLine(
              percent: 20,
              grossCents: 12000,
              netCents: 10000,
              vatCents: 2000,
              invoiceCount: 1),
        ],
        totalNetCents: 10000,
        totalVatCents: 2000,
        currency: 'EUR',
        invoiceCount: 1,
        createdAt: DateTime.utc(2026, 8, 11),
      );
      final xml = vatDeclarationXml(
        declaration: declaration,
        workspaceName: 'pezenas1',
        vatId: 'FR123',
        countryCode: 'FR', reference: ActiveTaxReference.current,);
      expect(xml, contains('deskilo-vat-1'));
      expect(xml, contains('<vat-id>FR123</vat-id>'));
      expect(xml, contains('percent="20.0"'));
      expect(xml, contains('code="08"'));
      expect(xml, contains('<vat-cents>2000</vat-cents>'));
    });

    test('a correction line survives the stored JSON', () {
      final line = VatDeclarationLine.fromJson({
        ..._correction.toJson(),
        'corrects_start': '2026-09-01',
        'corrects_end': '2026-09-30',
      });
      expect(line.isCorrection, isTrue);
      expect(line.corrects, 'sep');
      expect(line.correctsStart, DateTime(2026, 9));
      expect(line.toJson()['corrects_end'], '2026-09-30');
      expect(
        VatDeclarationLine.fromJson(const {
          'percent': 20,
          'net_cents': 1,
          'vat_cents': 0,
        }).isCorrection,
        isFalse,
        reason: 'a period\'s own line, as 0402 stored it',
      );
    });

    test('France: a correction in the Treasury\'s favour adds to its rate '
        'line, one in the declarant\'s goes to line 21', () {
      const due = VatDeclarationLine(
        percent: 20,
        grossCents: 1200,
        netCents: 1000,
        vatCents: 200,
        invoiceCount: 1,
        corrects: 'aug',
      );
      const own = VatDeclarationLine(
        percent: 20,
        grossCents: 12000,
        netCents: 10000,
        vatCents: 2000,
        invoiceCount: 1,
      );
      final boxes = vatFormBoxes('FR', const [own, _correction, due], reference: ActiveTaxReference.current);
      expect(boxes.singleWhere((b) => b.code == '08').vatCents, 2200,
          reason: 'VAT under-declared earlier is taxed on its rate line');
      expect(boxes.where((b) => b.code == '15'), isEmpty,
          reason: 'line 15 is input VAT paid back, not output VAT');
      expect(boxes.singleWhere((b) => b.code == '21').vatCents, 400);

      // Germany (§ 17 UStG): the correction lowers the rate's box.
      final de = vatFormBoxes('DE', const [
        VatDeclarationLine(
            percent: 19,
            grossCents: 11900,
            netCents: 10000,
            vatCents: 1900,
            invoiceCount: 1),
        VatDeclarationLine(
            percent: 19,
            grossCents: -5950,
            netCents: -5000,
            vatCents: -950,
            invoiceCount: 1,
            corrects: 'sep'),
      ], reference: ActiveTaxReference.current);
      expect(de.singleWhere((b) => b.code == 'Kz 81').vatCents, 950);
    });

    test('the XML names what a correction corrects', () {
      final xml = vatDeclarationXml(
        declaration: VatDeclaration(
          id: 'oct',
          workspaceId: 'ws-1',
          periodStart: DateTime(2026, 10),
          periodEnd: DateTime(2026, 10, 31),
          status: 'prepared',
          lines: [
            VatDeclarationLine.fromJson({
              ..._correction.toJson(),
              'corrects_start': '2026-09-01',
            }),
          ],
          totalNetCents: -2000,
          totalVatCents: -400,
          currency: 'EUR',
          invoiceCount: 1,
          createdAt: DateTime.utc(2026, 10, 2),
        ),
        workspaceName: 'pezenas1',
        vatId: 'FR123',
        countryCode: 'FR', reference: ActiveTaxReference.current,);
      expect(xml, contains('correction="true"'));
      expect(xml, contains('corrects="sep"'));
      expect(xml, contains('corrects-start="2026-09-01"'));
      expect(xml, contains('code="21"'));
    });

  });

  group('declarations screen (#534)', () {
    Future<DemoMoney> pump(
      WidgetTester tester, {
      String regime = 'vat_registered',
      List<VatDeclaration> declarations = const [],
      bool owner = true,
    }) async {
      final workspace = FakeWorkspaceRepository.withWorkspace();
      workspace.workspaces[0] =
          workspace.workspaces[0].copyWith(vatRegime: regime);
      if (!owner) {
        // #4655 -- a member who reads the finances, and is not the owner.
        final matrix = workspace.workspaces[0].rolePermissions;
        workspace.workspaces[0] = workspace.workspaces[0].copyWith(rolePermissions: {
          ...matrix,
          'member': [...matrix['member'] as List, 'viewFinances'],
        });
        workspace.myMember = workspace.myMember.copyWith(isOwner: false, isAdmin: false);
      }
      final money = DemoMoney()
        // The e-invoicing channel is configured: it still transmits no
        // VAT return (#2357).
        ..einvoiceGateway =
            const EInvoiceGatewayConfig(configured: true);
      money.vatDeclarations.addAll(declarations);
      money.invoices.add(_invoice(
        'a',
        DateTime(kTestNow.year, kTestNow.month, 3),
        const [
          InvoiceLine(label: 'Desk', amountCents: 12000, vatPercent: 20),
        ],
      ));
      await tester.binding.setSurfaceSize(const Size(900, 1600));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        ProviderScope(
          overrides:
              standardTestOverrides(money: money, workspace: workspace),
          child: const DeskiloApp(),
        ),
      );
      await tester.pumpAndSettle();
      final context = tester.element(find.byType(Scaffold).first);
      unawaited(GoRouter.of(context).push('/vat-declarations'));
      await tester.pumpAndSettle();
      return money;
    }

    testWidgets('prepare stores the month\'s return, computed for it',
        (tester) async {
      final money = await pump(tester);

      await tester.tap(find.byKey(const ValueKey('vat-decl-generate')));
      await tester.pumpAndSettle();

      final declaration = money.vatDeclarations.single;
      expect(declaration.status, 'prepared');
      expect(declaration.totalNetCents, 10000);
      expect(declaration.totalVatCents, 2000);
      expect(declaration.invoiceCount, 1);
      expect(
          find.byKey(ValueKey('vat-decl-${declaration.id}')), findsOneWidget);
    });

    // #4655 -- the server lets a finance reader read the declarations; only the owner prepares and files them.
    testWidgets('a finance reader reads the declarations; preparing says it is the owner\'s', (tester) async {
      await pump(tester, owner: false);
      expect(find.byKey(const ValueKey('vat-decl-period')), findsOneWidget, reason: 'the page opens for them');
      expect(find.byKey(const ValueKey('vat-decl-generate')), findsNothing);
      expect(find.byKey(const ValueKey('vat-decl-owner-files')), findsOneWidget, reason: 'the withheld action says why');
    });

    // #1076 — the settlement is not a sale; its sources are. On the cash
    // basis the screen took its invoices from the accounting view (which
    // removes the settlement and allocates its payment to the sources)
    // but its matches RAW, so the settlement's match resolved to no
    // invoice and was skipped while the sources carried no match of
    // their own. The declared total came out zero.
    testWidgets('a regrouped invoice paid in the period is still declared',
        (tester) async {
      final workspace = FakeWorkspaceRepository.withWorkspace();
      workspace.workspaces[0] = workspace.workspaces[0].copyWith(
        vatRegime: 'vat_registered',
        invoiceLegal: const {'vat_exigibility': 'payment'},
      );
      final money = DemoMoney()
        ..vatReturnBasis = VatTaxPointBasis.receipt;
      final issued = DateTime(kTestNow.year, kTestNow.month, 3);
      final a = _invoice('a', issued, const [
        InvoiceLine(label: 'Desk', amountCents: 12000, vatPercent: 20),
      ]).copyWith(settledByInvoiceId: 's');
      final b = _invoice('b', issued, const [
        InvoiceLine(label: 'Desk', amountCents: 12000, vatPercent: 20),
      ]).copyWith(settledByInvoiceId: 's');
      final settlement = _invoice('s', issued, const [
        InvoiceLine(label: 'Regrouped', amountCents: 24000, vatPercent: 20),
      ]).copyWith(
        kind: InvoiceKind.settlement,
        settles: const [
          SettledSource(
            invoiceId: 'a',
            number: 'INV-a',
            period: '2026-08',
            totalCents: 12000,
          ),
          SettledSource(
            invoiceId: 'b',
            number: 'INV-b',
            period: '2026-08',
            totalCents: 12000,
          ),
        ],
      );
      money.invoices.addAll([a, b, settlement]);
      money.invoiceMatchesStore['s'] = InvoiceMatch(
        invoiceId: 's',
        paidCents: 24000,
        resolution: 'exact',
        matchedAt: DateTime(kTestNow.year, kTestNow.month, 10),
        byName: 'Flo',
      );
      await tester.binding.setSurfaceSize(const Size(900, 1600));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        ProviderScope(
          overrides:
              standardTestOverrides(money: money, workspace: workspace),
          child: const DeskiloApp(),
        ),
      );
      await tester.pumpAndSettle();
      final context = tester.element(find.byType(Scaffold).first);
      unawaited(GoRouter.of(context).push('/vat-declarations'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('vat-decl-generate')));
      await tester.pumpAndSettle();

      final declaration = money.vatDeclarations.single;
      expect(declaration.totalVatCents, 4000,
          reason: 'two €120 invoices at 20%, paid through one settlement');
      expect(declaration.totalNetCents, 20000);
    });

    testWidgets('nothing transmits a return, even with a configured channel',
        (tester) async {
      final money = await pump(tester);
      await tester.tap(find.byKey(const ValueKey('vat-decl-generate')));
      await tester.pumpAndSettle();
      final id = money.vatDeclarations.single.id;

      expect(find.byKey(ValueKey('vat-decl-send-$id')), findsNothing);
      expect(find.byKey(ValueKey('vat-decl-filed-$id')), findsOneWidget);
    });

    testWidgets('mark as filed needs the receipt, then locks the return',
        (tester) async {
      final money = await pump(tester);
      await tester.tap(find.byKey(const ValueKey('vat-decl-generate')));
      await tester.pumpAndSettle();
      final id = money.vatDeclarations.single.id;

      await tester.tap(find.byKey(ValueKey('vat-decl-filed-$id')));
      await tester.pumpAndSettle();
      // nobody could read here which bills the return leaves out: filing asks about that first
      await tester.tap(find.byKey(const ValueKey('vat-file-anyway-confirm')));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      final confirm = find.byKey(const ValueKey('vat-decl-filed-confirm'));
      expect(tester.widget<FilledButton>(confirm).onPressed, isNull,
          reason: 'no receipt reference, no filing');
      await tester.enterText(
          find.byKey(const ValueKey('vat-decl-receipt')), ' EFI-0042 ');
      await tester.pumpAndSettle();
      await tester.tap(confirm);
      await tester.pumpAndSettle();

      final filed = money.vatDeclarations.single;
      expect(filed.isFiled, isTrue);
      expect(filed.submittedChannel, 'manual');
      expect(filed.submittedReceipt, 'EFI-0042');
      // Filed → no action changes it any more.
      expect(find.byKey(ValueKey('vat-decl-filed-$id')), findsNothing);
      expect(find.textContaining('EFI-0042'), findsOneWidget);
    });

    testWidgets('the period list follows the stored filing period (#2357)',
        (tester) async {
      final workspace = FakeWorkspaceRepository.withWorkspace();
      workspace.workspaces[0] = workspace.workspaces[0].copyWith(
        vatRegime: 'vat_registered',
        invoiceLegal: const {'vat_declaration_period': 'annual'},
      );
      final money = DemoMoney();
      await tester.binding.setSurfaceSize(const Size(900, 1600));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        ProviderScope(
          overrides:
              standardTestOverrides(money: money, workspace: workspace),
          child: const DeskiloApp(),
        ),
      );
      await tester.pumpAndSettle();
      final context = tester.element(find.byType(Scaffold).first);
      unawaited(GoRouter.of(context).push('/vat-declarations'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Annual'), findsOneWidget,
          reason: 'the note names the stored period');
      await tester.tap(find.byKey(const ValueKey('vat-decl-generate')));
      await tester.pumpAndSettle();
      final declaration = money.vatDeclarations.single;
      expect(declaration.periodStart, DateTime(kTestNow.year));
      expect(declaration.periodEnd, DateTime(kTestNow.year, 12, 31));
    });

    testWidgets('a correction line names the return it corrects (#2357)',
        (tester) async {
      await pump(tester, declarations: [VatDeclaration(
        id: 'oct',
        workspaceId: 'ws-1',
        periodStart: DateTime(2026, 10),
        periodEnd: DateTime(2026, 10, 31),
        status: 'prepared',
        lines: [
          VatDeclarationLine.fromJson({
            ..._correction.toJson(),
            'corrects_start': '2026-09-01',
            'corrects_end': '2026-09-30',
          }),
        ],
        totalNetCents: -2000,
        totalVatCents: -400,
        currency: 'EUR',
        invoiceCount: 1,
        createdAt: DateTime.utc(2026, 10, 2),
      )]);

      expect(find.byKey(const ValueKey('vat-decl-correction-oct-sep')),
          findsOneWidget);
      expect(find.textContaining('Correction of September 2026'),
          findsOneWidget);
      expect(find.textContaining('A filed return never changes'),
          findsOneWidget);
    });

    testWidgets('an exempt workspace hits the regime gate, and the owner is led to the setting (#4695)',
        (tester) async {
      await pump(tester, regime: 'exempt');
      expect(
          find.byKey(const ValueKey('vat-decl-regime-gate')), findsOneWidget);
      expect(find.byKey(const ValueKey('vat-decl-generate')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('vat-decl-open-vat-settings')));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 300));
      }
      expect(find.byKey(const ValueKey('legal-identity-regime')), findsOneWidget,
          reason: 'the VAT status is set on the legal identity page');
    });

    testWidgets('#4695 a reader who does not set the regime is told, and offered no way to a page not theirs',
        (tester) async {
      await pump(tester, regime: 'exempt', owner: false);
      expect(find.byKey(const ValueKey('vat-decl-regime-gate')), findsOneWidget);
      expect(find.byKey(const ValueKey('vat-decl-open-vat-settings')), findsNothing);
    });
  });
}
