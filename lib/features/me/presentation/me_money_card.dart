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
import '../../../core/privacy/private_values.dart';
import '../../../core/theme/personal_theme.dart';
import 'kit/me_tokens.dart';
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
    required this.expanded,
    required this.read,
    required this.failed,
    required this.onRetry,
    required this.onOpen,
  });

  final bool expanded;
  final MeMoneyRead? read;
  final bool failed;
  final VoidCallback onRetry;
  final VoidCallback onOpen;

  @override
  ConsumerState<MeMoneyView> createState() => _MeMoneyViewState();
}

class _MeMoneyViewState extends ConsumerState<MeMoneyView> {
  /// The eye: null follows the privacy choice; true or false is the person's choice for this view.
  bool? _shown;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final read = widget.read;
    return OverviewSection(
      sectionKey: 'me-money',
      title: l10n.meMoneyTitle,
      expanded: widget.expanded,
      children: [
        if (read != null)
          ..._body(context, read, _shown ?? !ref.watch(privateValuesMaskedProvider))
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

  List<Widget> _body(BuildContext context, MeMoneyRead read, bool shown) {
    final l10n = context.l10n;
    final hasAmounts = read.pay.isNotEmpty || read.receive.isNotEmpty;
    return [
      if (hasAmounts)
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: IconButton(
            key: const ValueKey('me-money-eye'),
            tooltip: shown ? l10n.meMoneyHideAll : l10n.meMoneyShowAll,
            icon: Icon(shown ? Icons.visibility_off_outlined : Icons.visibility_outlined),
            onPressed: () => setState(() => _shown = !shown),
          ),
        ),
      Wrap(
        spacing: MeSpace.s3,
        runSpacing: MeSpace.s3,
        children: [
          for (final e in read.pay.entries)
            _Pill(key: ValueKey('me-money-pay-${e.key}'), pay: true, currency: e.key, cents: e.value, shown: shown),
          for (final e in read.receive.entries)
            _Pill(key: ValueKey('me-money-receive-${e.key}'), pay: false, currency: e.key, cents: e.value, shown: shown),
        ],
      ),
      // A business that did not answer is named; never a zero, never "Nothing due".
      if (read.missing.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: MeSpace.s2),
          child: Text(
            l10n.meMoneyUnavailable(read.missing.join(', ')),
            key: const ValueKey('me-money-missing'),
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: PersonalTheme.of(context).secondaryText),
          ),
        )
      else if (!hasAmounts && !read.stillReading)
        Text(l10n.meMoneyNothingDue, key: const ValueKey('me-money-nothing-due')),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton.icon(
          key: const ValueKey('me-money-open'),
          style: TextButton.styleFrom(minimumSize: const Size(0, MeLayout.minTarget)),
          icon: const Icon(Icons.arrow_forward),
          label: Text(l10n.meMoneyOpen),
          onPressed: widget.onOpen,
        ),
      ),
    ];
  }
}

/// One currency's amount, to pay or to receive: its own tint, a direction arrow and a word, never colour alone.
class _Pill extends ConsumerWidget {
  const _Pill({super.key, required this.pay, required this.currency, required this.cents, required this.shown});

  final bool pay;
  final String currency;
  final int cents;
  final bool shown;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final states = MeTokens.of(context).states;
    final ink = pay ? states.warning : states.success;
    final text = Theme.of(context).textTheme;
    final amount = shown
        ? ref.watch(personalFormatProvider).moneyNamed(currency).formatMinor(cents)
        : '$currency $privateValueMask';
    final word = pay ? l10n.meOverviewAttentionToPay : l10n.meMoneyToReceive;
    return Semantics(
      label: shown ? '$word: $amount' : '$word: ${l10n.financesAmountHidden}',
      excludeSemantics: true,
      child: Container(
        constraints: const BoxConstraints(minWidth: MeLayout.pillMinWidth),
        padding: const EdgeInsets.all(MeSpace.s4),
        decoration: BoxDecoration(
          color: pay ? states.warningTint : states.successTint,
          borderRadius: MeRadius.cardAll,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(pay ? Icons.south_east : Icons.north_west, size: MeSpace.s4, color: ink),
              const SizedBox(width: MeSpace.s1),
              Text(word, style: text.labelLarge?.copyWith(color: ink, fontWeight: FontWeight.w700)),
            ]),
            const SizedBox(height: MeSpace.s1),
            Text(
              amount,
              style: text.headlineSmall?.copyWith(
                color: ink,
                fontWeight: FontWeight.w800,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
