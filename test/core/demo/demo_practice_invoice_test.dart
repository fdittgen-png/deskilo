// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4833 -- a document issued in the Demo names the space's own business, the persona who issued it and the customer
// the owner reviewed, never the test fixture's `Test Space`, `Flo` or `1 Rue Test`; the practice Lindner Beratung
// invoices its services with German VAT at its rate in force under its own series; its owner holds no subscription;
// its legal identity is complete; and the fixture check refuses a space whose invoices its own legal-identity page
// forbids, or whose parties the session does not name.
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/floor_plan_repository.dart';
import 'package:deskilo/core/demo/data/reservation_repository.dart';
import 'package:deskilo/core/demo/data/workspace_repository.dart';
import 'package:deskilo/core/demo/dataset/demo_cast.dart';
import 'package:deskilo/core/demo/dataset/demo_fixture_check.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/seed/demo_newcomers_seed.dart';
import 'package:deskilo/core/demo/seed/demo_practice_seed.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_test/flutter_test.dart';

/// The test fixture's own parties, which a Demo document must never print.
const _fixtureNames = ['Test Space', 'Flo', 'Ana'];

void main() {
  late DemoFixture fixture;
  late DemoSpaceParts practice;
  late DemoMoney money;
  late String lastMonth;

  setUp(() {
    fixture = DemoFixture.build();
    practice = fixture.space(DemoSpaceKey.practice);
    money = practice.money;
    final now = money.clock();
    final last = DateTime(now.year, now.month - 1);
    lastMonth = yearMonth(last.year, last.month);
  });

  test('the practice issues last month\'s invoice to the client reviewed: its services, German VAT at its rate in '
      'force, the next number of its own series, its own name and address, issued by its owner', () async {
    final preview = await money.invoiceQueries.previewInvoice(
      workspaceId: demoPracticeSpaceId,
      memberId: demoPracticeNewClient,
      period: lastMonth,
    );
    expect(preview.lines, isNotEmpty, reason: 'the new client is the month\'s invoice to issue');
    final next = await money.numbering.previewDocumentNumber(demoPracticeSpaceId, 'invoice');
    expect(next, startsWith('PRACTICE-'));

    final id = await money.invoiceCommands.createInvoice(
      workspaceId: demoPracticeSpaceId,
      memberId: demoPracticeNewClient,
      period: lastMonth,
    );
    final issued = money.invoices.singleWhere((i) => i.id == id);
    final row = practice.workspaces.workspaces.singleWhere((w) => w.id == demoPracticeSpaceId);

    expect(issued.number, next);
    expect(issued.lines.map((l) => l.kind).toSet(), {'service'}, reason: 'a practice sells services, no place');
    expect(issued.lines.map((l) => l.label), containsAll(['Consultation hour', 'Workshop, half a day']));
    expect(issued.lines.map((l) => l.label).join(' '), isNot(contains('Subscription')));
    expect(issued.lines.map((l) => l.vatPercent).toSet(), {19});
    expect(issued.vatTotals, hasLength(1));
    expect(issued.vatTotals.single.percent, 19);
    expect(issued.vatTotals.single.grossCents, issued.totalCents);
    expect(issued.vatTotals.single.vatCents, greaterThan(0));
    expect(issued.memberName, practice.workspaces.memberNames[demoPracticeNewClient]);
    expect(issued.memberAddress, demoPracticeMoneyWords.memberAddress);
    expect(issued.workspaceName, demoPracticeName);
    expect(issued.workspaceAddress, row.address);
    expect(issued.issuerName, demoCast.first.name, reason: 'the owner who issued it');
    for (final placeholder in _fixtureNames) {
      expect([issued.memberName, issued.workspaceName, issued.issuerName], isNot(contains(placeholder)));
    }
    expect(issued.memberAddress, isNot(contains('Rue Test')));
  });

  test('the owner of a business without places holds no subscription, no half-day allowance and nothing to invoice',
      () async {
    final owner = demoCast.first.memberId;
    final statement = await money.accountQueries.fetchStatement(owner, lastMonth);
    expect(statement.subscriptionPct, 0);
    expect(statement.feeCents, 0);
    expect(statement.includedHalfDays, 0);
    final preview = await money.invoiceQueries.previewInvoice(
      workspaceId: demoPracticeSpaceId,
      memberId: owner,
      period: lastMonth,
    );
    expect(preview.lines, isEmpty, reason: 'the owner is not her own client');
  });

  test('the practice\'s legal identity is complete: VAT number, trade register, a default rate in force, VAT '
      'management on', () {
    final row = practice.workspaces.workspaces.singleWhere((w) => w.id == demoPracticeSpaceId);
    expect(row.vatId, startsWith('DE'));
    expect(row.legalId, demoPracticeTradeRegister);
    expect(InvoiceLegal.fromJson(row.invoiceLegal).registration, demoPracticeTradeRegister);
    expect(resolveEnabledFeatures(row.featureFlags), contains(WorkspaceFeature.vatManagement));
    final defaults = money.vatRates.where((r) => r.active && r.isDefault);
    expect(defaults.map((r) => r.percent), [19]);
  });

  test('a document issued in the main space names its own business and the persona who issued it', () async {
    final home = fixture.space(DemoSpaceKey.home);
    final now = home.money.clock();
    final last = DateTime(now.year, now.month - 1);
    final id = await home.money.invoiceCommands.createInvoice(
      workspaceId: demoFirstSpaceId,
      memberId: demoStudioNord,
      period: yearMonth(last.year, last.month),
      kind: InvoiceKind.usage,
    );
    final issued = home.money.invoices.singleWhere((i) => i.id == id);
    final row = home.workspaces.workspaces.singleWhere((w) => w.id == demoFirstSpaceId);
    expect(issued.workspaceName, row.name);
    expect(issued.workspaceAddress, row.address);
    expect(issued.issuerName, home.workspaces.memberNames[home.workspaces.myMember.id]);
    for (final placeholder in _fixtureNames) {
      expect([issued.workspaceName, issued.issuerName], isNot(contains(placeholder)));
    }
    expect(issued.workspaceAddress, isNot(contains('2 Place du Marché')));
  });

  group('the fixture check', () {
    List<String> check(DemoSpaceParts space) => validateDemoFixture(
      workspaces: space.workspaces,
      plan: space.floorPlan,
      reservations: space.reservations,
      money: space.money,
    );

    test('holds every Demo space, each naming its parties', () {
      expect(fixture.validateAllSpaces(), isEmpty);
    });

    test('refuses a space registered for VAT that issues invoices with no default rate in force', () {
      expect(check(practice), isEmpty);
      money.vatRates = [for (final r in money.vatRates) r.copyWith(isDefault: false)];
      expect(check(practice).join(' '), contains('no default rate in force'));
      money.vatRates = const [];
      expect(check(practice).join(' '), contains('no default rate in force'));
    });

    test('refuses a session that does not name its seller or its buyers', () {
      final problems = validateDemoFixture(
        workspaces: FakeWorkspaceRepository.withWorkspace(),
        plan: FakeFloorPlanRepository(),
        reservations: FakeReservationRepository(),
        money: DemoMoney(),
      ).join(' ');
      expect(problems, contains('no seller'));
      expect(problems, contains('no buyer'));
    });
  });
}
