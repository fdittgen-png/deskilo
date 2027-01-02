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

import '../../seed/demo_flags.dart' show demoIssuesInvoices;
import '../demo_customers_domain.dart' show BillingParty;
import '../demo_money.dart';
import '../workspace_repository.dart';

/// The business an issued document comes from (its name and address, whether it charges VAT and issues invoices)
/// and the person who issued it.
typedef DemoSeller = ({String name, String address, bool chargesVat, bool issuesInvoices, String issuer});

/// What a document issued from [m] names as its seller and issuer, and whether it charges VAT.
({String name, String address, String issuer, bool chargesVat}) demoIssuerOf(DemoMoney m) =>
    switch (m.invoiceQueries.buyers.seller?.call()) {
      final s? => (name: s.name, address: s.address, issuer: s.issuer, chargesVat: s.chargesVat),
      // the test fake's own space and member (FakeWorkspaceRepository.withWorkspace)
      null => (name: 'Test Space', address: '2 Place du Marché, 34120 Pézenas', issuer: 'Flo', chargesVat: false),
    };

/// The issuer a document for the customer named [buyer] states: the person who acts, or the business where they are that
/// customer, as the server writes it.
String demoIssuedBy(DemoMoney m, {required String buyer}) {
  final seller = demoIssuerOf(m);
  return seller.issuer.isEmpty || seller.issuer == buyer ? seller.name : seller.issuer;
}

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
  DemoSeller seller() {
    // the space's own row; the development twin, which lists none of its own, issues as the business it copies
    final business = workspaces.workspaces.where((w) => w.id == workspaces.myMember.workspaceId).firstOrNull ??
        workspaces.workspaces.first;
    return (
      name: business.name,
      address: business.address,
      chargesVat: vatRegimeFromWire(business.vatRegime) == VatRegime.vatRegistered,
      issuesInvoices: demoIssuesInvoices(business.featureFlags),
      issuer: workspaces.memberNames[workspaces.myMember.id] ?? '',
    );
  }

  money.invoiceQueries.buyers
    ..seller ??= seller
    ..of ??= demoMemberBuyer(workspaces);
}

/// The buyer an invoice of a member of [workspaces] names: the member's name and, for a customer the business
/// manages, the address on its identity.
({String name, String address}) Function(String memberId) demoMemberBuyer(FakeWorkspaceRepository workspaces) =>
    (memberId) {
      final m = workspaces.memberOf(memberId);
      final who = m != null && m.isManaged ? m.managedIdentity : null;
      final address = who == null ? '' : _addressLine(who.street, who.postalCode, who.city);
      return (name: workspaces.memberNames[memberId] ?? '', address: address);
    };

/// An address as an invoice of the Demo names it, on one line.
String _addressLine(String street, String postalCode, String city) => [
  street.trim(),
  '${postalCode.trim()} ${city.trim()}'.trim(),
].where((p) => p.isNotEmpty).join(', ');

/// The buyer an invoice of a customer among [customers] names: the company, else the person, at the address of its record.
({String name, String address})? Function(String subjectId) demoCustomerBuyer(
  Iterable<BillingParty> Function() customers,
) => (subjectId) => switch (customers().where((p) => p.subjectId == subjectId).firstOrNull) {
  final p? => (name: p.displayName, address: _addressLine(p.draft.street, p.draft.postalCode, p.draft.city)),
  null => null,
};
