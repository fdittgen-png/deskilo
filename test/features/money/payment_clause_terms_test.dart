// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4522 (FIN-15, PR b, item 7) -- an invoice issued under a payment-term profile prints its clauses from the profile's numbers,
// in the reader's language; the statute of a late penalty and of a recovery indemnity is the seller country's wording from the
// tax reference; the business's own text still wins; an invoice issued under no profile prints as it always did.
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/presentation/report_strings_l10n.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_fr.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'clause_rules_support.dart';

const _en = ReportStrings();

const _terms = ClauseTerms(
  dueDays: 30,
  endOfMonth: true,
  discountPercent: 2,
  discountDays: 10,
  latePenaltyRate: 10,
  recoveryIndemnityMinor: 4000,
  currency: 'EUR',
);

LegalClauseSnapshot _snap(
  String country, {
  ClauseTerms? terms = _terms,
  PaymentTerms clauses = PaymentTerms.empty,
  CustomerCapacity capacity = CustomerCapacity.business,
}) => LegalClauseSnapshot(sellerCountry: country, buyerCapacity: capacity, clauses: clauses, terms: terms);

void main() {
  final reference = ActiveTaxReference.current;
  String statute(String key, String country) => reference.mentionFor(key, country)!;

  test('the four clauses are written from the profile, each statute from the seller country\'s reference', () {
    final q = qualifyClauses(_snap('FR'), _en, reference: reference);
    expect(q.paymentTerms, const QualifiedClause('Payment due 30 days after the invoice date, end of month.', ClauseBasis.owner));
    expect(q.escompte.text, 'Discount of 2% for payment within 10 days.');
    expect(q.latePenalty.text, 'Late-payment penalty: 10% per year. ${statute('late_penalty', 'FR')}');
    expect(q.recoveryIndemnity.text,
        'Fixed recovery indemnity for collection costs: 40.00 EUR. ${statute('recovery_indemnity', 'FR')}');
    expect(statute('late_penalty', 'FR'), contains('L441-10'));
  });

  test('another member state cites the Directive; a country outside the Union cites nothing', () {
    final be = qualifyClauses(_snap('BE'), _en, reference: reference);
    expect(be.recoveryIndemnity.text, endsWith(statute('recovery_indemnity', 'BE')));
    expect(statute('recovery_indemnity', 'BE'), contains('2011/7/EU'));
    final gb = qualifyClauses(_snap('GB'), _en, reference: reference);
    expect(gb.latePenalty.text, 'Late-payment penalty: 10% per year.');
  });

  test('the reader\'s language writes the words; the statute stays the seller country\'s', () {
    final fr = reportStringsOf(AppLocalizationsFr(), formatLocale: 'fr_FR');
    final q = qualifyClauses(_snap('DE'), fr, reference: reference);
    expect(q.paymentTerms.text, 'Paiement à 30 jours de la date de facture, fin de mois.');
    expect(q.latePenalty.text, startsWith('Pénalités de retard : 10'));
    expect(q.latePenalty.text, endsWith(statute('late_penalty', 'DE')));
    expect(q.recoveryIndemnity.text, contains('40,00'));
  });

  test('the business\'s own text wins; what the profile leaves out falls to the rule of old', () {
    final q = qualifyClauses(
      _snap('FR',
          terms: const ClauseTerms(dueDays: 0),
          clauses: const PaymentTerms(latePenalty: 'Interest at the agreed rate.')),
      _en,
      reference: reference,
    );
    expect(q.paymentTerms.text, 'Payment on receipt.');
    expect(q.latePenalty, const QualifiedClause('Interest at the agreed rate.', ClauseBasis.owner));
    expect(q.recoveryIndemnity, QualifiedClause(_en.recoveryDefault, ClauseBasis.statutoryDefault));
  });

  test('a consumer is never owed the recovery indemnity, from a profile either', () {
    final q = qualifyClauses(_snap('FR', capacity: CustomerCapacity.consumer), _en, reference: reference);
    expect(q.recoveryIndemnity.basis, ClauseBasis.notApplicable);
    expect(q.recoveryIndemnity.text, isEmpty);
  });

  test('an invoice issued under no profile prints as it always did', () {
    final before = qualifyClauses(_snap('FR', terms: null), _en, reference: reference);
    expect(before.paymentTerms, QualifiedClause(_en.paymentTermsDefault, ClauseBasis.statutoryDefault));
    expect(before.latePenalty.text, _en.latePenaltyDefault);
  });

  test('the snapshot reads its terms, and none where it froze none', () {
    final s = LegalClauseSnapshot.fromJson({
      'seller_country': 'FR',
      'terms': {'due_days': 45, 'end_of_month': false, 'late_penalty_rate': 12.5, 'currency': 'EUR'},
    });
    expect(s.terms?.dueDays, 45);
    expect(s.terms?.latePenaltyRate, 12.5);
    expect(s.terms?.recoveryIndemnityMinor, isNull);
    expect(LegalClauseSnapshot.fromJson({'seller_country': 'FR'}).terms, isNull);
  });

  test('the English words are the en ARB\'s', () {
    final en = reportStringsOf(lookupAppLocalizations(const Locale('en')), formatLocale: 'en');
    for (final (days, eom) in [(0, false), (0, true), (1, false), (30, false), (30, true)]) {
      expect(_en.termsDue(days, eom), en.termsDue(days, eom));
    }
    expect(_en.termsDiscount('2%', 1), en.termsDiscount('2%', 1));
    expect(_en.termsDiscount('2%', 10), en.termsDiscount('2%', 10));
    expect(_en.termsLatePenalty('10%'), en.termsLatePenalty('10%'));
    expect(_en.termsRecovery('€40.00'), en.termsRecovery('€40.00'));
  });
}
