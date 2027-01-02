// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A field of a business's number with what can be told of it underneath: that a digit is mistyped, that a postal code is
// too short. It warns and never refuses; the rules are in party_number_doubts.dart.
import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../l10n/context_l10n.dart';
import '../parties/party_number_doubts.dart';
import '../theme/app_spacing.dart';
import '../theme/personal_theme.dart';

/// The field [child] over [number], with the doubt [doubtOf] has about it underneath.
class PartyNumberCheck extends StatefulWidget {
  const PartyNumberCheck({
    super.key,
    required this.number,
    this.besides = const [],
    required this.doubtOf,
    required this.child,
  });

  /// What is typed in the field.
  final TextEditingController number;

  /// The other fields the doubt depends on: the country, the registration number beside a VAT number.
  final List<TextEditingController> besides;

  /// What is wrong with the text as it is now; null for nothing that can be told.
  final PartyNumberDoubt? Function(String number) doubtOf;

  final Widget child;

  @override
  State<PartyNumberCheck> createState() => _PartyNumberCheckState();
}

/// Keeps whether the person is in the field: a number that may only be unfinished is not doubted while it is typed.
class _PartyNumberCheckState extends State<PartyNumberCheck> {
  bool _typing = false;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Focus(
        canRequestFocus: false,
        skipTraversal: true,
        includeSemantics: false,
        onFocusChange: (inside) => setState(() => _typing = inside),
        child: widget.child,
      ),
      ListenableBuilder(
        listenable: Listenable.merge([widget.number, ...widget.besides]),
        builder: (context, _) {
          final doubt = widget.doubtOf(widget.number.text);
          if (doubt == null || (doubt.unfinished && _typing)) return const SizedBox.shrink();
          return _DoubtLine(doubt: doubt, number: widget.number.text);
        },
      ),
    ],
  );
}

/// The sign of a warning and the sentence of [doubt] about [number], read out as it appears.
class _DoubtLine extends StatelessWidget {
  const _DoubtLine({required this.doubt, required this.number});

  final PartyNumberDoubt doubt;
  final String number;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = PersonalTheme.of(context).warning;
    return Semantics(
      key: ValueKey('number-doubt-${doubt.name}'),
      container: true,
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.only(top: AppSpacing.xs),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.warning_amber_rounded, size: AppSpacing.lg, color: color),
            const SizedBox(width: AppSpacing.xs),
            Expanded(
              child: Text(
                partyNumberDoubtText(context.l10n, doubt, number),
                style: theme.textTheme.bodySmall?.copyWith(color: color),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The sentence about [doubt] of the number [number].
String partyNumberDoubtText(AppLocalizations l10n, PartyNumberDoubt doubt, String number) => switch (doubt) {
  PartyNumberDoubt.digits => l10n.partyNumberDigits,
  PartyNumberDoubt.sirenLength => l10n.partyNumberSirenLength,
  PartyNumberDoubt.vatForm => l10n.partyNumberVatForm(vatNumberCountry(number)),
  PartyNumberDoubt.otherSiren => l10n.partyNumberOtherSiren,
  PartyNumberDoubt.postalCode => l10n.partyNumberPostalCode,
};
