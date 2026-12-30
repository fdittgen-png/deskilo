// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3599 — what I owe, over my open documents on a phone and in the panel beside them at the desk: one sum per currency and
// never one across currencies; a credit taken off the invoices of the business that issued it only; a credit a business
// still holds for me said apart; a sum marked late only where an invoice in that currency is, and how much is late under it.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/privacy/hides_again.dart';
import '../../../../core/privacy/private_values.dart';
import '../../../../core/ui/me_kit/me_card.dart';
import '../../../../core/ui/me_kit/me_entry.dart' show MeStanding;
import '../../../../core/ui/me_kit/me_tokens.dart';
import '../../domain/finance_overview.dart';

class FinancesOwedSummary extends ConsumerStatefulWidget {
  const FinancesOwedSummary({super.key, required this.data, required this.nowOf, this.hides = false});

  /// My production documents, as the lists show them.
  final FinanceOverview data;
  /// The present moment of a business: the date chosen for a test business, else real time.
  final DateTime Function(String businessId) nowOf;

  /// Whether the sums wait until they are asked for, as the amounts of the documents under them do: on a phone, which is
  /// read where others can see it.
  final bool hides;

  /// Whether there is a sum to say at all.
  static bool says(FinanceOverview data) =>
      data.owedByCurrency.isNotEmpty || data.beingValidatedByCurrency.isNotEmpty || data.inMyFavourByCurrency.isNotEmpty;

  @override
  ConsumerState<FinancesOwedSummary> createState() => _OwedState();
}

class _OwedState extends ConsumerState<FinancesOwedSummary> with HidesAgain {
  /// The eye: null follows the privacy choice; true or false is the person's choice for this view.
  bool? _shown;

  @override
  void hideAgain() {
    // only what was shown by hand: hidden by hand stays hidden, whatever the privacy choice is
    if (_shown ?? false) setState(() => _shown = null);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n, t = MeTokens.of(context), data = widget.data;
    final money = personalFormatOf(context);
    final shown = !widget.hides || (_shown ?? !ref.watch(privateValuesMaskedProvider));
    final late = data.overdueByCurrency(widget.nowOf);
    final overdue = data.payable.where((i) => i.overdueAt(widget.nowOf(i.networkId))).length;
    String amount(String currency, int cents) =>
        shown ? money.moneyNamed(currency).formatMinor(cents) : l10n.financesAmountMasked(currency);
    MeSum sum(String key, MapEntry<String, int> e, String word, IconData sign, Color color) => MeSum(
      word: word,
      sign: sign,
      color: color,
      amountKey: ValueKey('$key-${e.key}'),
      amount: amount(e.key, e.value),
      said: shown ? null : l10n.financesAmountHidden,
    );
    return Padding(
      key: const ValueKey('finances-summary'),
      padding: const EdgeInsetsDirectional.fromSTEB(MeSpace.s4, MeSpace.s2, MeSpace.s2, MeSpace.s1),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: MeSpace.s2,
              children: [
                Wrap(
                  spacing: MeSpace.s2,
                  runSpacing: MeSpace.s2,
                  children: [
                    for (final e in data.owedByCurrency.entries)
                      sum(
                        'finances-to-pay',
                        e,
                        l10n.cashHubToPay,
                        Icons.south_east_rounded,
                        late.containsKey(e.key) ? t.states.danger : t.states.warning,
                      ),
                    // #3682 — paid, the business has not confirmed yet: outside To pay
                    for (final e in data.beingValidatedByCurrency.entries)
                      sum('finances-being-validated', e, l10n.financesBeingValidated, MeStanding.waiting.sign!, t.accent),
                    for (final e in data.inMyFavourByCurrency.entries)
                      sum('finances-credit', e, l10n.financesYourCredit, Icons.north_west_rounded, t.states.success),
                  ],
                ),
                if (overdue > 0)
                  Text(
                    [
                      l10n.financesOverdueCount(overdue),
                      // where a business does not say what is left to pay, the count stands alone
                      for (final e in late.entries)
                        if (e.value > 0) amount(e.key, e.value),
                    ].join(' · '),
                    key: const ValueKey('finances-overdue'),
                    semanticsLabel: shown ? null : l10n.financesOverdueHidden(overdue),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: t.states.danger).meSelected,
                  ),
              ],
            ),
          ),
          if (widget.hides)
            IconButton(
              key: const ValueKey('finances-summary-eye'),
              tooltip: shown ? l10n.meMoneyHideAll : l10n.meMoneyShowAll,
              icon: Icon(shown ? Icons.visibility_off_outlined : Icons.visibility_outlined),
              onPressed: () => setState(() => _shown = !shown),
            ),
        ],
      ),
    );
  }
}
