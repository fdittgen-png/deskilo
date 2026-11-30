// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4533 -- what a VAT file takes from what the return recorded (1038) instead of the business as it stands: the party the return was
// prepared for, and the facts of the filing profile row it names. Pure: the screen reads the rows and asks what is missing.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';
import 'package:deskilo_vat_declaration/deskilo_vat_declaration.dart' show VatReturnFiler;

import '../domain/vat_filing_files.dart';
import '../domain/vat_filing_profile.dart';

/// The party [filer] recorded, its basis read from the tax-point choice it kept.
VatFilingParty vatFilingPartyOf(VatReturnFiler filer, {required TaxReferenceSet reference}) => VatFilingParty(
  countryCode: filer.countryCode,
  name: filer.name,
  street: filer.street,
  postalCode: filer.postalCode,
  city: filer.city,
  vatId: filer.vatId,
  legalId: filer.legalId,
  onReceipts: vatTaxPointBasis(filer.countryCode, VatTaxPointOption.fromWire(filer.vatTaxPoint), reference: reference).onReceipts,
);

/// The facts of the profile row [p]; the empty facts without one.
VatFilingFacts vatFilingFactsOf(VatFilerProfile? p) => p == null
    ? const VatFilingFacts()
    : VatFilingFacts(
        taxNumber: p.taxNumber,
        declarantFiscalCode: p.text(VatFilingFactKeys.declarantFiscalCode),
        declarantRole: p.text(VatFilingFactKeys.declarantRole),
        monthlyRefund: p.flag(VatFilingFactKeys.monthlyRefund),
        immediateSupply: p.flag(VatFilingFactKeys.immediateSupply),
        cashCriterionRecipient: p.flag(VatFilingFactKeys.cashCriterionRecipient),
      );

/// Whether [p] holds every fact the add-on [asked] for, so the file asks nothing.
bool vatFilingFactsKept(Set<String> asked, VatFilerProfile? p) {
  if (p == null) return asked.isEmpty;
  if (asked.contains('taxNumber') && p.taxNumber.isEmpty) return false;
  if (asked.contains('italianDeclarant') &&
      (p.text(VatFilingFactKeys.declarantFiscalCode).isEmpty || p.text(VatFilingFactKeys.declarantRole).isEmpty)) {
    return false;
  }
  if (asked.contains('spanishFacts') &&
      !const [VatFilingFactKeys.monthlyRefund, VatFilingFactKeys.immediateSupply, VatFilingFactKeys.cashCriterionRecipient]
          .every(p.facts.containsKey)) {
    return false;
  }
  return true;
}

/// The profile row that keeps the [facts] answered for a file of [asked], from [validFrom]: the next file asks them no more.
VatFilerProfile vatFilerProfileOf(VatFilingFacts facts, Set<String> asked, {required DateTime validFrom}) => VatFilerProfile(
  validFrom: validFrom,
  taxNumber: asked.contains('taxNumber') ? facts.taxNumber : '',
  facts: {
    if (asked.contains('italianDeclarant')) ...{
      VatFilingFactKeys.declarantFiscalCode: facts.declarantFiscalCode,
      VatFilingFactKeys.declarantRole: facts.declarantRole,
    },
    if (asked.contains('spanishFacts')) ...{
      VatFilingFactKeys.monthlyRefund: facts.monthlyRefund,
      VatFilingFactKeys.immediateSupply: facts.immediateSupply,
      VatFilingFactKeys.cashCriterionRecipient: facts.cashCriterionRecipient,
    },
  },
);
