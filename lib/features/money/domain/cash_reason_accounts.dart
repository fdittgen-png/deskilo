// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where the books take the money of a cash reason: each issuer names an account of its own chart for the reason, of any
// type but revenue, or leaves the money on money in transit. The server enforces the same (save_book_mapping).
import 'book_chart.dart';
import 'cash_reason.dart';

/// Whether a reason with these [uses] moves cash at all: only then do the books ask where the money goes.
bool cashReasonMovesCash(Set<CashReasonProcess> uses) =>
    uses.contains(CashReasonProcess.paidIn) || uses.contains(CashReasonProcess.paidOut);

/// The entry kind the money of the reason [code] is booked to while the reason has no account of its own: a cost for
/// the built-in expense, money in transit for every other one.
BookRole cashReasonFallbackRole(String? code) =>
    BuiltinCashReason.of(code ?? '') == BuiltinCashReason.expense ? BookRole.expenses : BookRole.clearing;

/// What one issuer can choose for a cash reason, and what holds today.
class CashReasonAccountChoice {
  const CashReasonAccountChoice({
    required this.issuerSiteId,
    required this.issuerName,
    required this.accounts,
    this.fallback,
    this.current,
  });

  final String issuerSiteId;
  final String issuerName;

  /// The accounts that may be chosen, without [fallback].
  final List<BookAccount> accounts;

  /// The account the money goes to without a choice; null while the chart names none.
  final BookAccount? fallback;

  /// The account the reason has today; null when its money goes where it goes without a choice.
  final BookAccount? current;

  /// Whether the reason can go without an account of its own: it has none, or there is an account to go back to.
  bool get offersFallback => current == null || fallback != null;
}

/// The choice each of [issuers] with a chart has for the reason [code] (null: a reason not saved yet) on [today].
List<CashReasonAccountChoice> cashReasonAccountChoices({
  required String? code,
  required List<({String id, String name})> issuers,
  required List<BookAccount> accounts,
  required List<BookMapping> mappings,
  required DateTime today,
}) {
  final role = cashReasonFallbackRole(code);
  BookAccount? inForce(String issuer, BookRole role, String? qualifier) {
    final version = bookMappingHistory(mappings, issuer, role, qualifier: qualifier)
        .where((m) => !m.effectiveFrom.isAfter(today))
        .firstOrNull;
    return accounts.where((a) => a.id == version?.accountId).firstOrNull;
  }

  return [
    for (final issuer in issuers)
      if (accounts.any((a) => a.issuerSiteId == issuer.id))
        () {
          final fallback =
              (code == null ? null : inForce(issuer.id, role, code)) ?? inForce(issuer.id, role, null);
          final own = code == null ? null : inForce(issuer.id, BookRole.cashReason, code);
          return CashReasonAccountChoice(
            issuerSiteId: issuer.id,
            issuerName: issuer.name,
            accounts: [
              for (final a in accounts)
                if (mappingProblem(BookRole.cashReason, a, issuer.id) == null && a.id != fallback?.id) a,
            ],
            fallback: fallback,
            current: own?.id == fallback?.id ? null : own,
          );
        }(),
  ];
}
