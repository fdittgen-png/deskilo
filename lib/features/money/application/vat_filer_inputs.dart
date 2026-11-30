// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4533 -- what a VAT file takes from what the return recorded (1038) instead of the business as it stands: the party the return was
// prepared for, and the facts of the filing profile row it names. Pure: the screen reads the rows and asks what is missing.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';
import 'package:deskilo_vat_declaration/deskilo_vat_declaration.dart' show VatDeclaration, VatReturnFiler;

import '../domain/vat_filing_files.dart';
import '../domain/vat_filing_profile.dart';
import 'vat_filing_profile_commands.dart';

/// The party [filer] recorded, its basis read from the tax-point choice it kept.
VatFilingParty _partyOf(VatReturnFiler filer, {required TaxReferenceSet reference}) => VatFilingParty(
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
bool _factsKept(Set<String> asked, VatFilerProfile? p) {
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

/// How the file of [declaration] is made: the party it is stated for (null: the business as it stands), the profile row whose facts it
/// takes, whether its facts were never recorded (a return filed before 1038), whether nothing needs asking, and whether the answers are
/// kept as the country's first row. [profiles] is null while the feature is off.
typedef VatFilePlan = ({VatFilingParty? party, VatFilingProfile? row, bool notRecorded, bool askNothing, bool keepAnswers});

VatFilePlan vatFilePlan(
  VatDeclaration declaration, {
  required List<VatFilingProfile>? profiles,
  required String? country,
  required Set<String> asked,
  required TaxReferenceSet? reference,
}) {
  final recorded = declaration.filer;
  if (profiles == null || country == null) {
    return (party: null, row: null, notRecorded: false, askNothing: false, keepAnswers: false);
  }
  final notRecorded = declaration.isFiled && recorded == null;
  final id = recorded?.profileId;
  final row = id == null ? vatFilingProfileAt(profiles, country, declaration.periodEnd) : profiles.where((p) => p.id == id).firstOrNull;
  return (
    party: recorded != null && reference != null ? _partyOf(recorded, reference: reference) : null,
    row: row,
    notRecorded: notRecorded,
    askNothing: !notRecorded && _factsKept(asked, row?.facts),
    keepAnswers: !notRecorded && row == null && asked.isNotEmpty,
  );
}

/// The filing profiles of the business while the feature is on: every row (a return names its row even once retired), and how the
/// facts answered for a file are kept so the next file asks them no more.
typedef VatFilerSource = ({List<VatFilingProfile> profiles, Future<void> Function(String country, VatFilerProfile facts) keep});

/// Reads the [VatFilerSource] of the current business; none while the feature is off or no business is open.
class VatFilerSources {
  const VatFilerSources({required this.on, required this.workspaceId, required this.profiles, required this.commands, required this.refresh});

  final bool on;
  final String? workspaceId;
  final Future<List<VatFilingProfile>> Function(String workspaceId) profiles;
  final VatFilingProfileCommands commands;
  final void Function(String workspaceId) refresh;

  Future<VatFilerSource?> read() async {
    final id = workspaceId;
    if (!on || id == null) return null;
    return (
      profiles: await profiles(id),
      keep: (String country, VatFilerProfile facts) async {
        // a refusal only means the next file asks again: the file itself is still saved
        await commands.save(id, countryCode: country, facts: facts);
        refresh(id);
      },
    );
  }
}
