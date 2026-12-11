// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4855 -- the VAT category a Demo line takes from who sells it and who buys it, as the server's issuer resolves it
// for an invoice and for a quote (standalone_invoice_issue_core -> supply_vat_category_for): the rule is the app's
// one twin of it, supplyVatCategory; this unit only reads its facts -- the seller (its country, its regime, its
// "Reverse charge for EU businesses" switch) and the buyer (a billing customer of the space, else a member).
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';

import '../../../demo_workspace_context.dart' show demoTaxReference;
import '../../workspace_repository.dart';

/// Who buys, for tax: the country, the stated capacity (`business`, `consumer`, `unknown`) and the treatment.
typedef DemoBuyerTax = ({String country, String capacity, VatTreatment treatment});

class DemoLineTax {
  DemoLineTax(this._business);

  /// The business that issues, as it stands when a document is frozen (null: none, every line domestic).
  final FakeWorkspaceRepository? Function() _business;

  /// Who a space's billing customer is for tax, when the subject is one (null: a member of the business).
  DemoBuyerTax? Function(String workspaceId, String subjectId)? customerOf;

  /// The category a [supply] line [workspaceId] sells to [subjectId] takes: '' when the seller's regime decides
  /// (the line is taxed at its rate), else the counterparty's (reverse charge, export, exempt) at no tax.
  String categoryOf(String workspaceId, String subjectId, String supply) {
    final business = _business();
    final seller = business?.workspaces
        .where((w) => w.id == workspaceId)
        .firstOrNull;
    // the issuer reads goods as a general supply; any other kind picks no rule
    final kind = switch (supply) {
      'goods' || 'general' => SupplyClass.general,
      'property' => SupplyClass.property,
      _ => null,
    };
    if (business == null || seller == null || kind == null) return '';
    final buyer = _buyer(business, workspaceId, subjectId);
    return supplyVatCategory(
      treatment: buyer.treatment,
      supply: kind,
      sellerVatRegistered: seller.vatRegime == 'vat_registered',
      sellerCountry: seller.countryCode,
      // a buyer without a country is where the business is
      buyerCountry: buyer.country.trim().isEmpty
          ? seller.countryCode
          : buyer.country,
      buyerCapacity: buyer.capacity,
      reverseChargeOn: InvoiceLegal.fromJson(seller.invoiceLegal).reverseCharge,
      reference: demoTaxReference(),
    );
  }

  DemoBuyerTax _buyer(
    FakeWorkspaceRepository business,
    String workspaceId,
    String subjectId,
  ) {
    if (customerOf?.call(workspaceId, subjectId) case final customer?) {
      return customer;
    }
    final member = [business.myMember, ...business.otherMembers]
        .where((m) => m.id == subjectId && m.workspaceId == workspaceId)
        .firstOrNull;
    return (
      country: '',
      capacity: member?.customerCapacity ?? 'unknown',
      treatment: VatTreatment.fromWire(member?.vatTreatment),
    );
  }
}
