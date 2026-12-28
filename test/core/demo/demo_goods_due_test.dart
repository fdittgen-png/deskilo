// SPDX-License-Identifier: AGPL-3.0-or-later
//
// An invoice issued during a visit in a French business of the Demo freezes when its tax falls due, as the server does,
// also when its draft names no payment terms. What the seed holds stays as it was, and a credit note follows its invoice.
import 'package:deskilo/core/demo/data/money/demo_standalone_invoice_commands.dart';
import 'package:deskilo/core/demo/demo_clock.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/seed/demo_practice_seed.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/domain/report_data.dart';
import 'package:deskilo/features/money/domain/standalone_invoice.dart';
import 'package:deskilo/features/money/providers/standalone_invoice_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/real_async.dart';

/// A day after the French rule of the goods came into force; the Demo's own day lies before it.
final _after = demoAt(2026, 12, 28, 10);

const _goods = StandaloneLine(
  description: 'Cable', quantity: '10', unitCode: 'm', unitLabel: 'm', unitPrice: '1.35',
  supply: 'goods', itemId: 'demo-item-cable',
);
const _service = StandaloneLine(description: 'Installation', quantity: '1', unitCode: 'piece', unitLabel: 'pc', unitPrice: '50');

/// What an invoice froze about the day of its tax.
({Object? all, Object? goods}) _frozen(Invoice i) =>
    (all: i.legalSnapshot?['vat_exigibility'], goods: i.legalSnapshot?[goodsExigibilityKey]);

void main() {
  /// The Demo opened on [now] in its home business, once the seed has issued its credited goods.
  Future<({DemoFixture fixture, DemoStandaloneInvoiceCommands commands})> visit({DateTime? now}) async {
    final fixture = DemoFixture.build(now: now);
    final container = ProviderContainer(overrides: demoOverrides(fixture))..listen(currentWorkspaceProvider, (_, _) {});
    addTearDown(container.dispose);
    await container.read(currentWorkspaceProvider.future);
    container.read(activeWorkspaceIdProvider.notifier).activate(demoFirstSpaceId);
    final commands = container.read(standaloneInvoiceCommandsProvider) as DemoStandaloneInvoiceCommands;
    final money = fixture.space(DemoSpaceKey.home).money;
    await untilReal(() async => money.invoices.any((i) => i.creditOfInvoiceId != null && i.source == 'standalone'), what: 'the credited goods of the seed');
    return (fixture: fixture, commands: commands);
  }

  /// Issues [lines] to a member in the home business of [demo].
  Future<Invoice> issue(DemoStandaloneInvoiceCommands commands, List<StandaloneLine> lines, DateTime day) async {
    final saved = await commands.saveDraft(
      workspaceId: demoFirstSpaceId,
      draft: StandaloneDraft(subjectMemberId: 'member-2', serviceDate: day, dueOn: day, lines: lines),
    );
    final issued = await commands.issue(
      workspaceId: demoFirstSpaceId, draftId: saved.draftId, revision: saved.revision, requestId: 'visit-${saved.draftId}',
    );
    return commands.money.invoices.firstWhere((i) => i.id == issued.invoiceId);
  }

  /// The first line of [invoice] credited whole.
  Future<Invoice> credit(DemoStandaloneInvoiceCommands commands, Invoice invoice) async {
    final line = creditableLines(invoice, commands.money.invoices).first;
    final issued = await commands.issueCreditNote(
      workspaceId: demoFirstSpaceId, invoiceId: invoice.id, requestId: 'credit-${invoice.id}',
      lines: [(lineId: line.lineId, quantity: '1')],
    );
    return commands.money.invoices.firstWhere((i) => i.id == issued.invoiceId);
  }

  test('goods and services sold in the visit freeze both days, print the sentence of the services, and are credited so', () async {
    final (:fixture, :commands) = await visit(now: _after);
    final day = DateTime(2026, 12, 28);
    final sold = await issue(commands, const [_goods, _service], day);
    expect(_frozen(sold), (all: 'payment', goods: goodsAtDelivery));
    expect(sold.goodsDue(day).single.on, day);
    expect(_frozen(await credit(commands, sold)), (all: 'payment', goods: goodsAtDelivery));
    final paper = invoiceReportData(
      const ReportStrings(), sold,
      proforma: false, copy: false, reference: ActiveTaxReference.current,
      workspace: fixture.workspaces.workspaces.firstWhere((w) => w.id == demoFirstSpaceId),
    );
    expect(paper['vat_exigibility_mention'], 'TVA sur les prestations de services acquittée sur les encaissements.');
  });

  test('a month invoiced in the visit freezes them too', () async {
    final (:fixture, :commands) = await visit(now: _after);
    final money = fixture.space(DemoSpaceKey.home).money;
    final id = await money.invoiceCommands.createInvoice(workspaceId: demoFirstSpaceId, memberId: 'member-2', period: '2026-12');
    expect(_frozen(commands.money.invoices.firstWhere((i) => i.id == id)), (all: 'payment', goods: goodsAtDelivery));
  });

  test('on the day the Demo stands on the rule of the goods is not in force: one day for everything', () async {
    final (:fixture, :commands) = await visit();
    final sold = await issue(commands, const [_goods], demoDateOf(fixture.seededAt));
    expect(_frozen(sold), (all: 'payment', goods: null));
  });

  test('the seeded invoices and their credit notes keep what they had', () async {
    final (:fixture, :commands) = await visit(now: _after);
    for (final key in [DemoSpaceKey.home, DemoSpaceKey.freelancer, DemoSpaceKey.shop]) {
      final seeded = fixture.space(key).money.invoices;
      expect(seeded.where((i) => _frozen(i) != (all: null, goods: null)).map((i) => i.number), isEmpty, reason: key.name);
    }
    final before = commands.money.invoices.firstWhere((i) => i.creditOfInvoiceId != null && i.source == 'standalone');
    final sold = commands.money.invoices.firstWhere((i) => i.id == before.creditOfInvoiceId);
    expect(sold.lines.single.dueAtDelivery, isTrue, reason: 'the seed sold goods');
    expect(_frozen(await credit(commands, sold)), (all: null, goods: null));
  });

  test('a credit note of an Italian business freezes the day of its invoice and prints its notes in January too', () async {
    final (:fixture, :commands) = await visit(now: _after);
    final businesses = fixture.workspaces.workspaces;
    final at = businesses.indexWhere((w) => w.id == demoFirstSpaceId);
    final italian = businesses[at] = businesses[at].copyWith(countryCode: 'IT', vatRegime: 'exempt', taxExemptionReason: '');
    final sold = await issue(commands, const [_service], DateTime(2026, 12, 28));
    expect(sold.legalSnapshot, isNot(contains(notesDayKey)), reason: 'an invoice has its own day');
    final note = await credit(commands, sold);
    expect(note.legalSnapshot?[notesDayKey], '2026-12-28');
    Object? printed(Invoice invoice) => invoiceReportData(
      const ReportStrings(), invoice.copyWith(issuedAt: DateTime(2027, 1, 8)),
      proforma: false, copy: false, reference: ActiveTaxReference.current, workspace: italian,
    )['exemption_reason'];
    expect(printed(note), contains('L. 190/2014'));
    expect(printed(sold), contains('D.Lgs. 117/2026'), reason: 'an invoice of January has the new words');
  });

  test('a business of the Demo in Germany freezes nothing it did not freeze', () async {
    final fixture = DemoFixture.build(now: _after);
    final practice = fixture.space(DemoSpaceKey.practice).money;
    expect(practice.standaloneInvoiceCommands.frozenFacts(demoPracticeSpaceId, demoPracticeNewClient), isNull);
  });
}
