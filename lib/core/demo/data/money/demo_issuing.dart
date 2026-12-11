// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4833 -- who a document issued in a session comes from and goes to, and the VAT it charges: the space's own row
// (its name and address), the person acting in it, the member it bills (their name, and the address on the identity
// the business keeps for them), and the space's default rate in force when it is registered for VAT. A test fake
// leaves the session's parties unset and its documents name the fake's own space, member and placeholders; every Demo
// space sets them before it is checked (demo_fixture_check.dart refuses one that does not), so the placeholders never
// reach a visitor's screen.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart' show TaxReferenceSet;

import '../../../../features/workspace/domain/member.dart';
import '../../../../features/workspace/domain/workspace.dart';
import '../demo_money.dart';
import '../workspace_repository.dart';

/// The business an issued document comes from and the person who issued it.
typedef DemoSeller = ({Workspace business, String issuer});

/// What a document issued from [m] names as its seller and issuer, and whether it charges VAT.
({String name, String address, String issuer, bool chargesVat}) demoIssuerOf(DemoMoney m) =>
    switch (m.invoiceQueries.buyers.seller?.call()) {
      final s? => (
        name: s.business.name,
        address: s.business.address,
        issuer: s.issuer,
        chargesVat: vatRegimeFromWire(s.business.vatRegime) == VatRegime.vatRegistered,
      ),
      // the test fake's own space and member (FakeWorkspaceRepository.withWorkspace)
      null => (name: 'Test Space', address: '2 Place du Marché, 34120 Pézenas', issuer: 'Flo', chargesVat: false),
    };

/// The person who acts on a document of [m]: who issued, voided or matched it.
String demoActorOf(DemoMoney m) => demoIssuerOf(m).issuer;

/// [lines] as a space that charges VAT issues them: each charge at the default rate in force, as the server stamps a
/// charge (`workspace_default_vat_percent`); a credit is money moving, never a supply. A space that charges none, or
/// a month that comes out negative (a credit note, #4859), keeps them as they are.
List<InvoiceLine> demoTaxedLines(DemoMoney m, List<InvoiceLine> lines) {
  final total = lines.fold(0, (sum, l) => sum + l.amountCents);
  if (!demoIssuerOf(m).chargesVat || total <= 0) return lines;
  final rate = m.defaultVatPercent;
  return [
    for (final l in lines)
      if (l.amountCents > 0 && l.vatPercent == 0) l.copyWith(vatPercent: rate) else l,
  ];
}

/// The breakdown the server freezes with a document of gross [lines], one entry per rate; empty when no line names a
/// rate.
List<InvoiceVatTotal> demoGrossVatTotals(List<InvoiceLine> lines) => lines.any((l) => l.vatPercent > 0)
    ? vatTotalsOf(
        [for (final l in lines) (amountCents: l.amountCents, vatPercent: l.vatPercent)],
        zeroCategory: 'O',
        reference: const TaxReferenceSet([]),
      )
    : const [];

/// Sets the parties of [money] from [workspaces], unless the session's seed already named them: the space's own row
/// and the member acting in it, and each member as the buyer.
void wireDemoParties(DemoMoney money, FakeWorkspaceRepository workspaces) {
  DemoSeller seller() => (
    // the space's own row; the development twin, which lists none of its own, issues as the business it copies
    business: workspaces.workspaces.where((w) => w.id == workspaces.myMember.workspaceId).firstOrNull ??
        workspaces.workspaces.first,
    issuer: workspaces.memberNames[workspaces.myMember.id] ?? '',
  );
  money.invoiceQueries.buyers
    ..seller ??= seller
    ..of ??= demoMemberBuyer(workspaces);
}

/// The buyer an invoice of a member of [workspaces] names: the member's name and, for a customer the business
/// manages, the address on its identity.
({String name, String address}) Function(String memberId) demoMemberBuyer(FakeWorkspaceRepository workspaces) =>
    (memberId) {
      final m = demoMemberIn(workspaces, memberId);
      final who = m != null && m.isManaged ? m.managedIdentity : null;
      final address = who == null
          ? ''
          : [
              who.street.trim(),
              '${who.postalCode.trim()} ${who.city.trim()}'.trim(),
            ].where((p) => p.isNotEmpty).join(', ');
      return (name: workspaces.memberNames[memberId] ?? '', address: address);
    };

/// The member [memberId] of [workspaces], or null.
Member? demoMemberIn(FakeWorkspaceRepository workspaces, String memberId) => [
  workspaces.myMember,
  ...workspaces.otherMembers,
].where((m) => m.id == memberId).firstOrNull;
