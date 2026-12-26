// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4164 B2 -- the documents a customer reads through a billing-access grant,
// grouped by the debtor they are owed by. Two debtors of one seller and one
// currency stay two groups: a person buying personally and for a company holds
// two subjects, and neither one's credit lowers the other's debt. Split from
// `finance_overview.dart`, which re-exports it.
import 'finance_overview.dart';

/// One billing-only subject of one business, with its documents.
class BilledSubject {
  const BilledSubject({
    required this.networkId,
    required this.workspaceId,
    required this.workspaceName,
    required this.subjectId,
    required this.invoices,
    this.billedAs = '',
    this.position = 1,
  });

  /// The business, qualified by its installation.
  final String networkId, workspaceId, workspaceName;

  /// The seller-local financial subject (`members.id`) the documents are owed by.
  /// Empty from a host that did not name it.
  final String subjectId;

  /// #4950 -- the debtor as the seller names it; empty when no document names one.
  final String billedAs;

  /// #4950 -- this card's place (from 1) among the cards of its business: what tells two unnamed debtors apart.
  final int position;

  /// Newest first.
  final List<FinanceInvoice> invoices;

  /// What stays open, per currency: this subject's invoices to pay less what
  /// is to be paid back on its own credit notes, never another subject's and
  /// never across currencies. A credit note with nothing to be paid back, or
  /// nothing known of it, opens no currency.
  Map<String, int> get openByCurrency {
    final out = <String, int>{};
    for (final i in invoices) {
      if (!i.isOpen || (i.isCreditNote && i.remainingCents == 0)) continue;
      out[i.currency] = (out[i.currency] ?? 0) + i.remainingCents;
    }
    return {for (final code in out.keys.toList()..sort()) code: out[code]!};
  }
}

extension FinanceBilled on FinanceOverview {
  /// The billing-only documents, one group per business and subject, by
  /// business name, then debtor name, then subject; each numbered within its
  /// business (#4950).
  List<BilledSubject> get billedGroups {
    final groups = <(String, String), List<FinanceInvoice>>{};
    for (final i in billed) {
      groups
          .putIfAbsent((i.networkId, i.financialSubjectId ?? ''), () => [])
          .add(i);
    }
    final sorted = [
      for (final e in groups.entries)
        BilledSubject(
          networkId: e.key.$1,
          workspaceId: e.value.first.workspaceId,
          workspaceName: e.value.first.workspaceName,
          subjectId: e.key.$2,
          billedAs: e.value.map((i) => i.billedAs?.trim() ?? '').firstWhere((n) => n.isNotEmpty, orElse: () => ''),
          invoices: [...e.value]
            ..sort((a, b) {
              final byTime = b.issuedAt.compareTo(a.issuedAt);
              return byTime != 0 ? byTime : b.id.compareTo(a.id);
            }),
        ),
    ]..sort((a, b) {
      final byName = a.workspaceName.compareTo(b.workspaceName);
      if (byName != 0) return byName;
      final bySource = a.networkId.compareTo(b.networkId);
      if (bySource != 0) return bySource;
      final byDebtor = a.billedAs.compareTo(b.billedAs);
      return byDebtor != 0 ? byDebtor : a.subjectId.compareTo(b.subjectId);
    });
    // #4950 -- the place of each card among its business's cards.
    final seen = <String, int>{};
    return [
      for (final g in sorted)
        BilledSubject(
          networkId: g.networkId,
          workspaceId: g.workspaceId,
          workspaceName: g.workspaceName,
          subjectId: g.subjectId,
          billedAs: g.billedAs,
          position: seen[g.networkId] = (seen[g.networkId] ?? 0) + 1,
          invoices: g.invoices,
        ),
    ];
  }
}
