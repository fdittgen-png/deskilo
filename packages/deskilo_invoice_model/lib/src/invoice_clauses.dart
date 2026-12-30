// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1916 — which payment clauses an invoice prints is decided by the law
// of the transaction and the customer's capacity, from facts frozen at
// issue; never by the reader's language or the seller's legal form.
//
// The facts are [LegalClauseSnapshot] (`invoices.legal_snapshot`, 0349):
// the owner's own clause texts plus the seller country and the buyer's
// capacity. [qualifyClauses] applies a small, bounded rule set:
//
//   * FR, business customer — the clauses art. L441-9 / L441-10 code de
//     commerce require on an invoice between professionals (late
//     penalties, the €40 fixed recovery indemnity of art. D441-5, the
//     discount conditions). The owner's text wins; without one the
//     workspace's existing default wording prints.
//   * DE, business customer — § 288 Abs. 2 and 5 BGB apply by law; § 14
//     Abs. 4 UStG does not make them an invoice mention, so nothing is
//     printed automatically. The owner's text prints.
//   * Consumer customer (FR or DE) — no automatic clause. The €40
//     indemnity is a claim against a business debtor only (art. L441-10
//     II code de commerce, § 288 Abs. 5 BGB), so it is never printed to
//     a consumer, even when typed. An owner's late penalty prints but
//     needs review: it may not override consumer protection.
//   * Capacity not stated — no automatic clause; the owner's texts print
//     and are flagged for review.
//   * Any other EU member state (#2356; Italy, Spain, Poland and Romania
//     wait for their national e-invoicing channel, #2358) — Directive 2011/7/EU gives every
//     member state the €40 recovery indemnity and statutory interest
//     between businesses, by law, without making them an invoice mention:
//     the owner's texts print, as for Germany; a consumer never gets the
//     indemnity.
//   * Outside the EU — no reviewed profile: nothing automatic, the owner's
//     texts print flagged, and no EU recovery indemnity.
//
// Every profile is `requiresReview`: these rules are the documented
// statutory references, not an authoritative legal review. A profile
// becomes reviewed only when someone with that authority says so.

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';
import 'package:meta/meta.dart';

import 'clause_terms.dart';
import 'flat_rate_regime.dart';
import 'invoice_legal.dart';
import 'payment_terms.dart';
import 'report_strings.dart';
import 'vat_compliance.dart';
import 'vat_goods_tax_point.dart';

/// Whether the customer acts as a business or as a consumer. Stated by
/// the seller (`members.customer_capacity`, the workspace default in
/// `invoice_legal`); never inferred from a VAT id or a company name. A
/// sole trader acting for their trade is [business].
enum CustomerCapacity {
  business('business'),
  consumer('consumer'),
  unknown('unknown');

  const CustomerCapacity(this.wire);
  final String wire;

  static CustomerCapacity fromWire(String? wire) => switch (wire) {
    'business' => business,
    'consumer' => consumer,
    _ => unknown,
  };

  /// What a customer buys as: what they stated themselves ([own], as stored), else what the business says in [legal] of
  /// its customers who stated nothing. The rule of the server's legal snapshot.
  static CustomerCapacity stated(String? own, {required InvoiceLegal legal}) => switch (fromWire(own)) {
    unknown => fromWire(legal.customerCapacity),
    final said => said,
  };
}

/// The rule set the clauses were qualified under.
enum LegalProfile {
  frBusiness,
  frConsumer,
  deBusiness,
  deConsumer,

  /// #2356 — any other EU member state, under Directive 2011/7/EU.
  euBusiness,
  euConsumer,

  /// #2359 — the United Kingdom: not in the Union, its own law (Late
  /// Payment of Commercial Debts (Interest) Act 1998). Nothing is
  /// automatic: the owner's own wording prints, a business customer only.
  gbBusiness,
  gbConsumer,

  /// #2360 — Switzerland: not in the Union, its own law (the Code of
  /// Obligations; no Directive default is invented). Nothing is automatic:
  /// the owner's own wording prints, a business customer only.
  chBusiness,
  chConsumer,

  /// #2361 — Canada: not in the Union, its own law (provincial; Quebec's
  /// Charter of the French Language asks for French documents, which the
  /// report language handles). Nothing is automatic: the owner's own
  /// wording prints, a business customer only.
  caBusiness,
  caConsumer,

  /// #2362 — the United States: no VAT, state law (the UCC and each state's
  /// prompt-payment rules). Nothing is automatic: the owner's own wording
  /// prints, a business customer only.
  usBusiness,
  usConsumer,

  /// The seller's country has no profile here; nothing is automatic.
  unsupported,

  /// An EU seller with the capacity not stated.
  capacityUnknown,
}

/// Why a clause prints (or not).
enum ClauseBasis {
  /// The owner's own text, applicable under the profile.
  owner,

  /// The workspace's default wording of a clause the profile requires.
  statutoryDefault,

  /// Printed, but the profile cannot confirm it applies (capacity not
  /// stated, consumer late penalty, unsupported profile).
  requiresReview,

  /// Not printed: the clause does not apply to this transaction.
  notApplicable,

  /// Not printed: nothing written, nothing required.
  none,
}

/// One qualified clause: what prints ('' = nothing) and why.
class QualifiedClause {
  const QualifiedClause(this.text, this.basis);
  final String text;
  final ClauseBasis basis;

  @override
  bool operator ==(Object other) =>
      other is QualifiedClause && other.text == text && other.basis == basis;

  @override
  int get hashCode => Object.hash(text, basis);

  @override
  String toString() => 'QualifiedClause($basis, "$text")';
}

/// The four payment clauses of one document, qualified.
class QualifiedClauses {
  const QualifiedClauses({
    required this.profile,
    required this.paymentTerms,
    required this.latePenalty,
    required this.recoveryIndemnity,
    required this.escompte,
  });

  final LegalProfile profile;
  final QualifiedClause paymentTerms;
  final QualifiedClause latePenalty;
  final QualifiedClause recoveryIndemnity;
  final QualifiedClause escompte;

  /// No profile here has had an authoritative legal review.
  bool get requiresReview => true;

  /// The clauses a person should look at before relying on the document.
  List<String> get deficiencies => [
    if (profile == LegalProfile.capacityUnknown) 'capacity_unknown',
    if (profile == LegalProfile.unsupported) 'profile_unsupported',
    for (final (key, clause) in [
      ('payment_terms', paymentTerms),
      ('late_penalty', latePenalty),
      ('recovery_indemnity', recoveryIndemnity),
      ('escompte', escompte),
    ])
      if (clause.basis == ClauseBasis.requiresReview)
        '${key}_review'
      else if (clause.basis == ClauseBasis.notApplicable)
        '${key}_not_applicable',
  ];
}

/// The legal facts of one invoice as frozen at issue (0349, schema 1).
class LegalClauseSnapshot {
  const LegalClauseSnapshot({
    this.schema = 1,
    this.sellerKind = '',
    this.sellerCountry = '',
    this.buyerCountry = '',
    this.buyerCapacity = CustomerCapacity.unknown,
    this.capacitySource = 'none',
    this.termsSource = 'workspace',
    this.clauses = PaymentTerms.empty,
    this.legalForm = '',
    this.registration = '',
    this.insurance = '',
    this.specialMentions = '',
    this.vatExigibility = 'invoice',
    this.goodsExigibility = '',
    this.notesOn = '',
    this.flatRateRegime = '',
    this.fingerprint = '',
    this.terms,
  });

  final int schema;
  final String sellerKind;
  final String sellerCountry;
  final String buyerCountry;
  final CustomerCapacity buyerCapacity;

  /// `member`, `workspace` or `none`.
  final String capacitySource;

  /// `member` or `workspace` — whose payment conditions were in force.
  final String termsSource;

  /// The OWNER'S texts in force at issue; '' where none was written.
  final PaymentTerms clauses;
  final String legalForm;
  final String registration;
  final String insurance;
  final String specialMentions;
  final String vatExigibility;

  /// When the tax on goods falls due (`vat_exigibility_goods`): `delivery`, or empty where the document has one rule for
  /// goods and services.
  final String goodsExigibility;

  /// The day whose statutory notes a credit note prints (`notes_on`): that of the invoice it credits. Empty where the
  /// document's own day decides.
  final String notesOn;

  /// The flat-rate regime of the seller at issue ([associationsFlatRate]), empty for the ordinary one.
  final String flatRateRegime;
  final String fingerprint;

  /// #4522 -- the payment-term profile in force at issue; null where the invoice was issued under none, and then the clauses
  /// print as they always did.
  final ClauseTerms? terms;

  bool get onPaymentBasis => vatExigibility == 'payment';

  factory LegalClauseSnapshot.fromJson(Map<dynamic, dynamic> json) {
    final r = JsonReader.of(json, context: 'legal_clause_snapshot');
    return LegalClauseSnapshot(
      schema: r.intOrNull('schema') ?? 1,
      sellerKind: r.stringOr('seller_kind'),
      sellerCountry: r.stringOr('seller_country'),
      buyerCountry: r.stringOr('buyer_country'),
      buyerCapacity:
          CustomerCapacity.fromWire(r.stringOrNull('buyer_capacity')),
      capacitySource: r.stringOr('capacity_source', 'none'),
      termsSource: r.stringOr('terms_source', 'workspace'),
      clauses: PaymentTerms.fromJson(r.objectOrEmpty('clauses')),
      legalForm: r.stringOr('legal_form'),
      registration: r.stringOr('registration'),
      insurance: r.stringOr('insurance'),
      specialMentions: r.stringOr('special_mentions'),
      vatExigibility: r.stringOr('vat_exigibility', 'invoice'),
      goodsExigibility: r.stringOr(goodsExigibilityKey),
      notesOn: r.stringOr(notesDayKey),
      flatRateRegime: r.stringOr(flatRateRegimeKey),
      fingerprint: r.stringOr('fingerprint'),
      terms: ClauseTerms.fromJson(r.objectOrEmpty('terms')),
    );
  }

  /// The same facts read from the LIVE settings — for documents that are
  /// not an issued invoice (statements, letters, previews). The member's
  /// own capacity wins over the workspace default, as in the SQL twin.
  /// A [reference] of one day (`TaxReferenceSet.on`) says when goods fall
  /// due by the policy in force on it.
  factory LegalClauseSnapshot.live({
    required InvoiceLegal legal,
    required String sellerCountry,
    String buyerCountry = '',
    PaymentTerms? memberTerms,
    String? memberCapacity,
    required TaxReferenceSet reference,
  }) {
    final member = CustomerCapacity.fromWire(memberCapacity);
    final capacity = CustomerCapacity.stated(memberCapacity, legal: legal);
    final exigibility = exigibilityOf(legal, sellerCountry, reference: reference);
    return LegalClauseSnapshot(
      sellerKind: legal.sellerKind,
      sellerCountry: sellerCountry.trim().toUpperCase(),
      buyerCountry: buyerCountry.trim().toUpperCase(),
      buyerCapacity: capacity,
      capacitySource: member != CustomerCapacity.unknown
          ? 'member'
          : capacity == CustomerCapacity.unknown
          ? 'none'
          : 'workspace',
      termsSource: PaymentTerms.sourceOf(memberTerms),
      clauses: PaymentTerms.ofLegal(legal).mergedWith(memberTerms),
      legalForm: legal.legalForm,
      registration: legal.registration,
      insurance: legal.insurance,
      specialMentions: legal.specialMentions,
      vatExigibility: exigibility,
      goodsExigibility: goodsExigibilityOf(exigibility, sellerCountry, reference: reference) ?? '',
      terms: memberTerms?.profile,
    );
  }
}

/// #3429 -- the payment-clause rules of the seller's country, as its add-on
/// declares them (`InvoiceMentionsContribution.profileFamily` and
/// `automaticClauses`), handed in by the host: this package knows no country.
class ClauseRules {
  const ClauseRules({required this.family, this.automaticClauses = const {}});

  /// The profile family (`fr`, `de`, ...): the prefix of [LegalProfile]'s
  /// `<family>Business` and `<family>Consumer`; '' for none.
  final String family;

  /// The clauses a business customer's invoice prints in the host's default
  /// wording when the owner wrote none (`latePenalty`, `recoveryIndemnity`,
  /// `escompte`).
  final Set<String> automaticClauses;
}

/// The profile [snapshot] falls under: the seller's country (where the
/// supply is made from -- the transaction law this bounded set knows, through
/// its [rules]) and the buyer's stated capacity. A seller whose country has no
/// rules of its own falls under the EU profiles.
@visibleForTesting
LegalProfile legalProfileOf(
  LegalClauseSnapshot snapshot, {
  required TaxReferenceSet reference,
  required ClauseRules? rules,
}) {
  final country = snapshot.sellerCountry.trim().toUpperCase();
  // #2358 -- a national clearance channel the app does not speak yet, or a
  // country without an `issuing_gate` row (#2479).
  if (!reference.issuesFor(country)) {
    return LegalProfile.unsupported;
  }
  final family = rules?.family ?? '';
  // A family the add-on declares must name a profile: a typo is a fault, not
  // a silent fall to the EU rules.
  LegalProfile? own(String capacity) => family.isEmpty
      ? null
      : LegalProfile.values.asNameMap()['$family$capacity'] ??
            (throw StateError('no legal profile for the clause family $family'));
  return switch (snapshot.buyerCapacity) {
    CustomerCapacity.business => own('Business') ?? LegalProfile.euBusiness,
    CustomerCapacity.consumer => own('Consumer') ?? LegalProfile.euConsumer,
    CustomerCapacity.unknown => LegalProfile.capacityUnknown,
  };
}

/// The four payment clauses [snapshot] prints. [strings] only supplies
/// the wording of a default in the reader's language — it never decides
/// whether a clause applies.
QualifiedClauses qualifyClauses(
  LegalClauseSnapshot snapshot,
  ReportStrings strings, {
  required TaxReferenceSet reference,
  required ClauseRules? rules,
}) {
  final profile = legalProfileOf(snapshot, reference: reference, rules: rules);
  final automatic = rules?.automaticClauses ?? const <String>{};
  // #4522 -- the owner's own text wins; a clause it left empty is the profile's, generated in the reader's language.
  final own = snapshot.terms
          ?.clauses(strings, reference: reference, sellerCountry: snapshot.sellerCountry)
          .mergedWith(snapshot.clauses) ??
      snapshot.clauses;
  QualifiedClause owned(String text, {required String orDefault}) {
    if (text.trim().isNotEmpty) {
      return QualifiedClause(text.trim(), ClauseBasis.owner);
    }
    return orDefault.isEmpty
        ? const QualifiedClause('', ClauseBasis.none)
        : QualifiedClause(orDefault, ClauseBasis.statutoryDefault);
  }

  QualifiedClause review(String text) => text.trim().isEmpty
      ? const QualifiedClause('', ClauseBasis.none)
      : QualifiedClause(text.trim(), ClauseBasis.requiresReview);

  const notApplicable = QualifiedClause('', ClauseBasis.notApplicable);
  final businessOnlyIndemnity = own.recoveryIndemnity.trim().isEmpty
      ? const QualifiedClause('', ClauseBasis.none)
      : notApplicable;

  // The payment terms are a contractual statement, the same in every
  // profile: the owner's text or the workspace's default wording.
  final terms = owned(own.paymentTerms, orDefault: strings.paymentTermsDefault);

  return switch (profile) {
    // Between professionals: the owner's text wins; the clauses the seller's
    // law makes automatic print the host's default wording without one.
    LegalProfile.frBusiness ||
    LegalProfile.deBusiness ||
    LegalProfile.euBusiness ||
    LegalProfile.gbBusiness ||
    LegalProfile.chBusiness ||
    LegalProfile.caBusiness ||
    LegalProfile.usBusiness => QualifiedClauses(
      profile: profile,
      paymentTerms: terms,
      latePenalty: owned(
        own.latePenalty,
        orDefault: automatic.contains('latePenalty')
            ? strings.latePenaltyDefault
            : '',
      ),
      recoveryIndemnity: owned(
        own.recoveryIndemnity,
        orDefault: automatic.contains('recoveryIndemnity')
            ? strings.recoveryDefault
            : '',
      ),
      escompte: owned(
        own.escompte,
        orDefault: automatic.contains('escompte')
            ? strings.escompteDefault
            : '',
      ),
    ),
    LegalProfile.frConsumer ||
    LegalProfile.deConsumer ||
    LegalProfile.euConsumer ||
    LegalProfile.gbConsumer ||
    LegalProfile.chConsumer ||
    LegalProfile.caConsumer ||
    LegalProfile.usConsumer => QualifiedClauses(
      profile: profile,
      paymentTerms: terms,
      latePenalty: review(own.latePenalty),
      recoveryIndemnity: businessOnlyIndemnity,
      escompte: owned(own.escompte, orDefault: ''),
    ),
    LegalProfile.capacityUnknown => QualifiedClauses(
      profile: profile,
      paymentTerms: terms,
      latePenalty: review(own.latePenalty),
      recoveryIndemnity: review(own.recoveryIndemnity),
      escompte: review(own.escompte),
    ),
    LegalProfile.unsupported => QualifiedClauses(
      profile: profile,
      paymentTerms: terms,
      latePenalty: review(own.latePenalty),
      recoveryIndemnity: isEuCountry(snapshot.sellerCountry, reference: reference)
          ? review(own.recoveryIndemnity)
          : businessOnlyIndemnity,
      escompte: review(own.escompte),
    ),
  };
}

/// #1916 — the clauses a LEGACY document (issued before 0349, no
/// snapshot) prints: exactly the pre-0344 rule — the workspace defaults
/// unless the seller is an association. Kept so an old invoice renders
/// as it always did; its evidence is unknown and nothing is reissued.
QualifiedClauses legacyClauses(
  InvoiceLegal legal,
  PaymentTerms terms,
  ReportStrings strings,
) {
  QualifiedClause pick(String value, String fallback, {bool b2b = true}) {
    if (value.trim().isNotEmpty) {
      return QualifiedClause(value.trim(), ClauseBasis.owner);
    }
    if (b2b && legal.isAssociation) {
      return const QualifiedClause('', ClauseBasis.none);
    }
    return QualifiedClause(fallback, ClauseBasis.statutoryDefault);
  }

  return QualifiedClauses(
    profile: LegalProfile.unsupported,
    paymentTerms: pick(
      terms.paymentTerms,
      strings.paymentTermsDefault,
      b2b: false,
    ),
    latePenalty: pick(terms.latePenalty, strings.latePenaltyDefault),
    recoveryIndemnity: pick(terms.recoveryIndemnity, strings.recoveryDefault),
    escompte: pick(terms.escompte, strings.escompteDefault),
  );
}
