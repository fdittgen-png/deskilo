// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4522 (FIN-15, PR b, item 7) -- the payment-term profile an invoice was issued under, as its legal snapshot froze it
// (`invoices.legal_snapshot -> 'terms'`), and the clause texts generated from it.
//
// The numbers are the profile's; the words are the reader's language ([ReportStrings]); the statute a clause rests on is the
// seller country's own wording from the tax reference (`exemption_text` rows `late_penalty` and `recovery_indemnity`, #2478) --
// never a sentence of the app's. A country outside the Union with no row of its own cites nothing.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';

import 'payment_terms.dart';
import 'place_of_supply.dart';
import 'report_strings.dart';

/// The profile's terms in force at issue.
class ClauseTerms {
  const ClauseTerms({
    required this.dueDays,
    this.endOfMonth = false,
    this.discountPercent,
    this.discountDays,
    this.latePenaltyRate,
    this.recoveryIndemnityMinor,
    this.currency = '',
  });

  /// The snapshot's `terms`, or null where the invoice was issued under none.
  static ClauseTerms? fromJson(Object? json) {
    if (json is! Map || json.isEmpty) return null;
    final r = JsonReader.of(json, context: 'legal_snapshot.terms');
    return ClauseTerms(
      dueDays: r.integer('due_days'),
      endOfMonth: r.isTrue('end_of_month'),
      discountPercent: r.doubleOrNull('discount_percent'),
      discountDays: r.intOrNull('discount_days'),
      latePenaltyRate: r.doubleOrNull('late_penalty_rate'),
      recoveryIndemnityMinor: r.intOrNull('recovery_indemnity_minor'),
      currency: r.stringOr('currency'),
    );
  }

  final int dueDays;
  final bool endOfMonth;
  final double? discountPercent;
  final int? discountDays;

  /// A yearly rate, in percent.
  final double? latePenaltyRate;

  /// In minor units of [currency].
  final int? recoveryIndemnityMinor;
  final String currency;

  /// The four clauses these terms state, in [strings]' language; '' where the profile states none. The statute of a late
  /// penalty and of a recovery indemnity follows its sentence, in the words of [sellerCountry]'s reference.
  PaymentTerms clauses(
    ReportStrings strings, {
    required TaxReferenceSet reference,
    required String sellerCountry,
  }) {
    String cited(String sentence, String key) {
      final statute = isEuCountry(sellerCountry, reference: reference)
          ? reference.mentionFor(key, sellerCountry)?.trim() ?? ''
          : '';
      return statute.isEmpty ? sentence : '$sentence $statute';
    }

    final pct = discountPercent;
    final days = discountDays;
    final rate = latePenaltyRate;
    final indemnity = recoveryIndemnityMinor;
    return PaymentTerms(
      paymentTerms: strings.termsDue(dueDays, endOfMonth),
      escompte: pct == null || days == null
          ? ''
          : strings.termsDiscount(strings.percentText(pct), days),
      latePenalty: rate == null
          ? ''
          : cited(strings.termsLatePenalty(strings.percentText(rate)), PaymentTerms.keyLatePenalty),
      recoveryIndemnity: indemnity == null
          ? ''
          : cited(strings.termsRecovery(strings.moneyText(indemnity, currency)), PaymentTerms.keyRecoveryIndemnity),
    );
  }
}
