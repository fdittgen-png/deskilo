// SPDX-License-Identifier: AGPL-3.0-or-later
import 'capability_descriptor.dart';
import 'generated_artifact.dart';
import 'supply_nature.dart';

/// A party of an issued document, as the registers read it: neutral data, no
/// application type.
class RegisterParty {
  const RegisterParty({
    this.name = '',
    this.company = '',
    this.country = '',
    this.vatId = '',
    this.legalId = '',
    this.postalCode = '',
  });

  final String name;
  final String company;
  final String country;
  final String vatId;
  final String legalId;
  final String postalCode;
}

/// One rate of an issued document: its category, the rate and the amounts in
/// minor units.
class RegisterVatLine {
  const RegisterVatLine({
    required this.percent,
    required this.category,
    required this.grossCents,
    required this.netCents,
    required this.vatCents,
    this.nature = SupplyNature.service,
  });

  final double percent;
  final String category;
  final int grossCents;
  final int netCents;
  final int vatCents;

  /// What this part of the category sells; a reverse charge at home and one abroad are two entries.
  final SupplyNature nature;
}

/// The receipts of a till that stand in a register as one entry: the sales of one day with consecutive numbers, or one
/// correction. The number of the document is the first of them.
class RegisterReceipts {
  const RegisterReceipts({
    required this.last,
    this.count = 1,
    this.corrects = '',
    this.correctedOn,
  });

  /// The last number of the entry; the first one again where it is a single receipt.
  final String last;

  /// How many receipts the entry holds.
  final int count;

  /// The number of the receipt a correction takes back; empty for sales.
  final String corrects;

  /// The day that receipt was issued on, where it is known.
  final DateTime? correctedOn;

  /// Whether the entry takes a sale back.
  bool get isCorrection => corrects.isNotEmpty;
}

/// An issued document, as the registers read it. [voided] documents stay in
/// the list so the add-on decides what a register leaves out.
class RegisterDocument {
  RegisterDocument({
    required this.number,
    required this.issuedAt,
    required this.currency,
    required this.totalCents,
    required List<RegisterVatLine> vatTotals,
    this.title = '',
    this.memberName = '',
    this.replacesNumber = '',
    this.correctionReason = '',
    this.voided = false,
    this.buyerParty,
    this.operationOn,
    this.vatFallsDueOn,
    this.receipts,
  }) : vatTotals = List.unmodifiable(vatTotals);

  final String number;
  final DateTime issuedAt;
  final String currency;
  final int totalCents;
  final List<RegisterVatLine> vatTotals;
  final String title;
  final String memberName;
  final String replacesNumber;
  final String correctionReason;
  final bool voided;
  final RegisterParty? buyerParty;

  /// The receipts of a till this entry stands for; null for an invoice. They name no buyer.
  final RegisterReceipts? receipts;

  /// The day the money of a deposit came in, where it is known and is not the day of the document; else null.
  final DateTime? operationOn;

  /// The day the return states the tax of a deposit on, where it is not the day of the document; null for every other document.
  final DateTime? vatFallsDueOn;

  /// The day it was issued on, date-only, on the clock [issuedAt] carries.
  DateTime get issuedOn => DateTime(issuedAt.year, issuedAt.month, issuedAt.day);

  /// The day that decides which period of a register the document stands in, date-only.
  DateTime get periodDay => vatFallsDueOn ?? issuedOn;

  /// Whether it stands in the days from [from] up to and without [to]: calendar days, on whatever clock they are given.
  bool standsIn(DateTime from, DateTime to) {
    DateTime day(DateTime d) => DateTime.utc(d.year, d.month, d.day);
    final on = day(periodDay);
    return !on.isBefore(day(from)) && on.isBefore(day(to));
  }

  /// A negative total is a credit note.
  bool get isCreditNote => totalCents < 0;

  /// The tax the document contains.
  int get vatCents => vatTotals.fold(0, (sum, t) => sum + t.vatCents);
}

/// The line a register's threshold row draws (`threshold` domain of the tax
/// reference), read by the host: the amount is data, never a literal here.
class RegisterThreshold {
  const RegisterThreshold({required this.cents, required this.currency});

  final int cents;
  final String currency;
}

/// What the host gives a register: the issued documents, who keeps the
/// register, the period `[from, to)` and the facts the host holds.
class RegisterContext {
  RegisterContext({
    required List<RegisterDocument> documents,
    required this.from,
    required this.to,
    this.sellerVatId = '',
    this.sellerName = '',
    this.activity = '',
    this.monthly = false,
    this.immediateSupply = false,
    this.threshold,
    Set<String> euMemberStates = const {},
    Map<String, String> euCodeAliases = const {},
  }) : documents = List.unmodifiable(documents),
       euMemberStates = Set.unmodifiable(euMemberStates),
       euCodeAliases = Map.unmodifiable(euCodeAliases);

  final List<RegisterDocument> documents;

  /// The period the register covers: `from` included, `to` excluded.
  final DateTime from;
  final DateTime to;

  /// Who keeps the register: the space's tax id and name.
  final String sellerVatId;
  final String sellerName;

  /// The activity code of the register's lines, when the country asks one.
  final String activity;

  /// Whether the space files monthly rather than quarterly.
  final bool monthly;

  /// Whether the space keeps its VAT books through the immediate-supply
  /// system, which exonerates it from some lists.
  final bool immediateSupply;

  /// The row `RegisterContribution.thresholdKey` names, in force on the last
  /// day of the period; null when the kind has no threshold or the reference
  /// holds no row.
  final RegisterThreshold? threshold;

  /// The member states of the EU and the alias codes (`EL` -> `GR`).
  final Set<String> euMemberStates;
  final Map<String, String> euCodeAliases;

  /// The same register over [documents].
  RegisterContext withDocuments(List<RegisterDocument> documents) => RegisterContext(
    documents: documents,
    from: from,
    to: to,
    sellerVatId: sellerVatId,
    sellerName: sellerName,
    activity: activity,
    monthly: monthly,
    immediateSupply: immediateSupply,
    threshold: threshold,
    euMemberStates: euMemberStates,
    euCodeAliases: euCodeAliases,
  );

  /// Whether [code] (trimmed, upper-cased, an alias resolved) is a member.
  bool isEu(String code) {
    final c = code.trim().toUpperCase();
    return euMemberStates.contains(euCodeAliases[c] ?? c);
  }
}

/// Why a register cannot be written.
enum RegisterProblem {
  /// The keeper's tax id is not one the register's channel accepts.
  vatNumber,

  /// A document holds an amount the register has no field for.
  unmappedAmount,

  /// The space keeps its books through the immediate-supply system and files
  /// no such list.
  exoneratedByImmediateSupply,

  /// #4938 -- a document is not in the register's own currency (Verifactu: EUR); refused, never converted.
  currency,
}

class RegisterRefusal implements Exception {
  const RegisterRefusal(this.problem);

  final RegisterProblem problem;

  @override
  String toString() => 'RegisterRefusal: ${problem.name}';
}

/// What a country's law asks as registers of issued invoices beside the
/// return. The country is the one in the capability id (`registers.ES`); the
/// kinds are the ids the host's register kind carries (`VatFilingContribution.
/// registers` lists the same ids for the declarations screen).
abstract class RegisterContribution {
  const RegisterContribution();

  CapabilityDescriptor get descriptor;

  /// The ids of the registers this add-on writes.
  Set<String> get kinds;

  /// The key of the `threshold` row a [kind] reads, or null when it has none.
  String? thresholdKey(String kind) => null;

  /// Whether the receipts of a till stand in a [kind]: the host reads them for such a kind only, and hands them over as
  /// documents with [RegisterDocument.receipts].
  bool takesReceipts(String kind) => false;

  /// Whether [raw] has the shape of the activity code the register's lines ask
  /// ([RegisterContext.activity]); the host validates what a person types
  /// before it writes. Accepts anything by default.
  bool acceptsActivity(String raw) => true;

  /// The file of [kind] for [context], or null when the period holds nothing
  /// to write. Throws [RegisterRefusal] when it cannot be written.
  GeneratedArtifact? generate(String kind, RegisterContext context);
}
