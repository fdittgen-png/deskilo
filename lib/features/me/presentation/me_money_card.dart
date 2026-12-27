// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4921 S2b -- Money on Me › Today: what I owe and what businesses hold for me, one pill per currency and never a
// sum across currencies. A business that did not answer is named as unavailable; it is never read as zero, and
// "Nothing due" is said only when every business answered. Amounts follow the person's privacy choice (masked until
// revealed); the card's eye shows or hides all of its amounts at once, for this view only, and changes no setting.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/privacy/hides_again.dart';
import '../../../core/privacy/private_values.dart';
import '../../../core/ui/me_kit/me_card.dart';
import '../../../core/ui/me_kit/me_says.dart';
import '../../../core/ui/me_kit/me_tokens.dart';
import '../../../l10n/app_localizations.dart';
import 'personal_overview_sections.dart';

/// What the Money card shows, read by its caller from the person's documents.
typedef MeMoneyRead = ({
  Map<String, int> pay,
  Map<String, int> receive,
  List<String> missing,
  bool stillReading,
});

/// The Money card: [read] is null while nothing was read yet, or when the read [failed].
class MeMoneyView extends ConsumerStatefulWidget {
  const MeMoneyView({
    super.key,
    required this.read,
    required this.failed,
    required this.onRetry,
    required this.onOpen,
  });

  final MeMoneyRead? read;
  final bool failed;
  final VoidCallback onRetry;
  final VoidCallback onOpen;

  @override
  ConsumerState<MeMoneyView> createState() => _MeMoneyViewState();
}

class _MeMoneyViewState extends ConsumerState<MeMoneyView> with HidesAgain {
  /// The eye: null follows the privacy choice; true or false is the person's choice for this view.
  bool? _shown;

  @override
  void hideAgain() {
    // only what was shown by hand: hidden by hand stays hidden, whatever the privacy choice is
    if (_shown ?? false) setState(() => _shown = null);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n, read = widget.read;
    final shown = _shown ?? !ref.watch(privateValuesMaskedProvider);
    final hasAmounts = read != null && (read.pay.isNotEmpty || read.receive.isNotEmpty);
    return OverviewSection(
      sectionKey: 'me-money',
      title: l10n.meMoneyTitle,
      end: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.end,
        children: [
          if (hasAmounts)
            IconButton(
              key: const ValueKey('me-money-eye'),
              tooltip: shown ? l10n.meMoneyHideAll : l10n.meMoneyShowAll,
              icon: Icon(shown ? Icons.visibility_off_outlined : Icons.visibility_outlined),
              onPressed: () => setState(() => _shown = !shown),
            ),
          if (read != null)
            TextButton(
              key: const ValueKey('me-money-open'),
              onPressed: widget.onOpen,
              child: Text(l10n.meMoneyOpen),
            ),
        ],
      ),
      children: [
        if (read != null)
          ..._body(l10n, read, hasAmounts: hasAmounts, shown: shown)
        else if (widget.failed)
          SourceUnavailable(
            key: const ValueKey('me-money-unavailable'),
            text: l10n.meMoneyUnavailable(l10n.meMoneyTitle),
            onRetry: widget.onRetry,
          )
        else
          const SectionLoading(key: ValueKey('me-money-loading')),
      ],
    );
  }

  List<Widget> _body(AppLocalizations l10n, MeMoneyRead read, {required bool hasAmounts, required bool shown}) => [
    if (hasAmounts)
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: MeSpace.s2),
        child: Wrap(
          spacing: MeSpace.s2,
          runSpacing: MeSpace.s2,
          children: [
            for (final e in read.pay.entries)
              _Sum(key: ValueKey('me-money-pay-${e.key}'), pay: true, currency: e.key, cents: e.value, shown: shown),
            for (final e in read.receive.entries)
              _Sum(key: ValueKey('me-money-receive-${e.key}'), pay: false, currency: e.key, cents: e.value, shown: shown),
          ],
        ),
      ),
    // A business that did not answer is named; never a zero, never "Nothing due".
    if (read.missing.isNotEmpty)
      MeNotice(key: const ValueKey('me-money-missing'), text: l10n.meMoneyUnavailable(read.missing.join(', ')))
    else if (!hasAmounts && !read.stillReading)
      OverviewWords(child: MeAllClear(l10n.meMoneyNothingDue, key: const ValueKey('me-money-nothing-due'))),
  ];
}

/// One currency's amount, to pay or to receive, hidden until it is shown.
class _Sum extends ConsumerWidget {
  const _Sum({super.key, required this.pay, required this.currency, required this.cents, required this.shown});

  final bool pay;
  final String currency;
  final int cents;
  final bool shown;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n, states = MeTokens.of(context).states;
    return MeSum(
      word: pay ? l10n.meOverviewAttentionToPay : l10n.meMoneyToReceive,
      sign: pay ? Icons.south_east_rounded : Icons.north_west_rounded,
      color: pay ? states.warning : states.success,
      amount: shown
          ? ref.watch(personalFormatProvider).moneyNamed(currency).formatMinor(cents)
          : l10n.financesAmountMasked(currency),
      said: shown ? null : l10n.financesAmountHidden,
    );
  }
}
