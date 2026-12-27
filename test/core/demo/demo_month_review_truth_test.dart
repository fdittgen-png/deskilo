// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4956 -- in every Demo business, what the month's overview proposes to
// invoice is what the previews say, customer by customer: the same customers,
// each named, at the preview's total of what is still to invoice, the month's
// invoices in the business's currency; no customer is left unread (an
// unavailable read is not a customer with nothing to bill); and a month no
// seed reaches proposes no charge and is read in full (zero, not unknown).
// Every read goes through the app's own providers, as the hub reads it.
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/seed/demo_newcomers_seed.dart' show demoIrisMoreau;
import 'package:deskilo/features/money/domain/invoicing_wizard.dart';
import 'package:deskilo/features/money/providers/invoice_book_providers.dart';
import 'package:deskilo/features/money/providers/invoicing_overview_providers.dart';
import 'package:deskilo/features/money/providers/money_queries_providers.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Who issues the business's invoices in the Demo: its owner, or the member
/// who owns the businesses without places (#4944).
DemoPersona _issuer(DemoSpaceKey key) => switch (key) {
  DemoSpaceKey.shop || DemoSpaceKey.freelancer || DemoSpaceKey.pilates => DemoPersona.member,
  _ => DemoPersona.owner,
};

Future<ProviderContainer> _open(DemoSpaceKey key) async {
  final fixture = DemoFixture.build()..becomePersona(_issuer(key));
  // the studio stays out of every list until its link opens it (#3631); the house abroad until it is added (#4005)
  if (key == DemoSpaceKey.studio) fixture.revealStudio();
  if (key == DemoSpaceKey.pilates) fixture.revealPilates();
  if (key == DemoSpaceKey.house) fixture.revealHouse();
  final container = ProviderContainer(overrides: demoOverrides(fixture))
    ..listen(currentWorkspaceProvider, (_, _) {});
  addTearDown(container.dispose);
  await container.read(currentWorkspaceProvider.future);
  container.read(activeWorkspaceIdProvider.notifier).activate(key.id);
  expect((await container.read(currentWorkspaceProvider.future))?.id, key.id);
  return container;
}

/// What of [period] is still to invoice for each active customer of the business, and for the one who left in it, by the previews: the total the
/// overview must propose.
Future<Map<String, int>> _expected(ProviderContainer container, String workspaceId, String period) async {
  final members = await container.read(workspaceMembersProvider.future);
  final invoices = await container.read(invoicesProvider.future);
  final queries = container.read(invoiceQueriesProvider);
  // the twin holds a copy of the people without the days they left on, so nobody who left owes it a month
  final home = workspaceId == DemoSpaceKey.home.id;
  final out = <String, int>{};
  for (final m in members.where((m) => (m.status == MemberStatus.active || (home && m.id == demoIrisMoreau)) && !m.isKiosk)) {
    final kind = remainingKindOf(invoices, m.id, period);
    if (kind == null) continue;
    final preview = await queries.previewInvoice(workspaceId: workspaceId, memberId: m.id, period: period);
    final lines = [for (final l in preview.lines) if (lineBelongsTo(l, kind)) l];
    if (lines.isEmpty) continue;
    out[m.id] = kind == InvoiceKind.full
        ? preview.totalCents
        : lines.fold<int>(0, (s, l) => s + l.amountCents + l.taxCents);
  }
  return out;
}

void main() {
  for (final key in DemoSpaceKey.values) {
    test('${key.label}: the month proposed is the previews\' own, customer by customer, read in full', () async {
      final container = await _open(key);
      final overview = await container.read(invoicingOverviewProvider.future);
      expect(overview.unchecked, isEmpty, reason: 'every customer was read: none is unknown');
      expect(
        {for (final e in overview.toInvoice) e.memberId: e.totalCents},
        await _expected(container, key.id, overview.period),
      );
      for (final e in overview.toInvoice) {
        expect(e.name.trim(), isNotEmpty, reason: '${key.label}: ${e.memberId} is named (#4945)');
        expect(e.totalCents, isNot(0), reason: '${key.label}: ${e.memberId}: a month of nothing proposes nothing (#4956)');
      }
      final invoices = await container.read(invoicesProvider.future);
      for (final i in invoices.where((i) => i.period == overview.period && !i.isVoided)) {
        expect(i.currency, key.currency, reason: '${key.label}: ${i.number} is in the business\'s currency');
      }
    });
  }

  // #4956 -- a month below zero is proposed for its credit note, never as an invoice: Pézenas member-7's April is the
  // credit note the month review issues and the Demo pays out (task walk 2, the invoicing journey).
  test('a month below zero is proposed for its credit note', () async {
    final container = await _open(DemoSpaceKey.home);
    final overview = await container.read(invoicingOverviewProvider.future);
    expect([for (final e in overview.toInvoice) if (e.totalCents < 0) (e.memberId, e.totalCents)], [('member-7', -4000)]);
  });

  // #4956 -- a read of the register asked before the reader is known waits for them, never answers empty.
  test('the register read straight after opening another business is the whole register', () async {
    final fixture = DemoFixture.build()..becomePersona(DemoPersona.owner);
    final container = ProviderContainer(overrides: demoOverrides(fixture))..listen(currentWorkspaceProvider, (_, _) {});
    addTearDown(container.dispose);
    await container.read(currentWorkspaceProvider.future);
    container.read(activeWorkspaceIdProvider.notifier).activate(DemoSpaceKey.london.id);
    await container.read(currentWorkspaceProvider.future);
    final invoices = await container.read(invoicesProvider.future);
    expect(invoices, hasLength(fixture.space(DemoSpaceKey.london).money.invoices.length));
  });

  test('a month no seed reaches proposes no charge, and is read in full', () async {
    final container = await _open(DemoSpaceKey.home);
    final now = (await container.read(invoicingOverviewProvider.future)).period;
    final year = int.parse(now.substring(0, 4)) + 2;
    final period = '$year${now.substring(4)}';
    final members = await container.read(workspaceMembersProvider.future);
    final queries = container.read(invoiceQueriesProvider);
    for (final m in members) {
      final preview = await queries.previewInvoice(workspaceId: DemoSpaceKey.home.id, memberId: m.id, period: period);
      expect(preview.lines.where((l) => l.kind != 'subscription'), isEmpty, reason: '${m.id}: no charge that far ahead');
    }
  });
}
