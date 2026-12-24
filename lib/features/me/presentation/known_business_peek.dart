// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One business that knows the person, in Me's peek: every capacity with its days, and the parts of the profile that
// reach it for that reason.
import 'package:flutter/material.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../domain/business_capacities.dart';
import 'business_capacity_words.dart';
import 'kit/me_tokens.dart';
import 'visibility_labels.dart';

/// The detail of [business], closed by its own button, Esc or a tap beside it.
class KnownBusinessPeek extends StatelessWidget {
  const KnownBusinessPeek({super.key, required this.business});

  final KnowingBusiness business;

  /// Draws the name, the capacities and the parts, scrolling where they do not fit.
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final t = MeTokens.of(context);
    final text = Theme.of(context).textTheme;
    final format = personalFormatOf(context);
    Widget heading(String words) => Padding(
      padding: const EdgeInsets.only(top: MeSpace.s5, bottom: MeSpace.s2),
      child: Text(words, style: text.titleSmall?.copyWith(color: t.text)),
    );
    Widget line(IconData icon, String words, [String? days]) => ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon, color: t.secondaryText),
      title: Text(words),
      subtitle: days == null ? null : Text(days),
    );
    return Material(
      key: const ValueKey('known-business-peek'),
      color: t.surface,
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(MeSpace.s5),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      business.name ?? l10n.meRefUnnamed,
                      style: text.titleLarge,
                    ),
                  ),
                  IconButton(
                    key: const ValueKey('known-business-peek-close'),
                    tooltip: MaterialLocalizations.of(
                      context,
                    ).closeButtonTooltip,
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              if (business.testSide)
                Text(
                  l10n.meTestBusiness,
                  style: text.bodyMedium?.copyWith(color: t.secondaryText),
                ),
              heading(l10n.meKnownAs),
              for (final c in business.capacities)
                line(
                  _icon(c.kind),
                  businessCapacityWord(l10n, c.kind),
                  businessCapacityDays(l10n, format, c),
                ),
              heading(l10n.meKnownParts),
              if (business.parts.isEmpty)
                Text(
                  l10n.meKnownNoParts,
                  style: text.bodyMedium?.copyWith(color: t.secondaryText),
                ),
              for (final part in business.parts)
                if (part == null)
                  line(Icons.help_outline, l10n.meKnownOtherPart)
                else
                  line(
                    visibilityFieldIcon(part),
                    visibilityFieldLabel(l10n, part),
                  ),
            ],
          ),
        ),
      ),
    );
  }

  /// The glyph of a capacity.
  static IconData _icon(BusinessCapacityKind kind) => switch (kind) {
    BusinessCapacityKind.member => Icons.badge_outlined,
    BusinessCapacityKind.request => Icons.hourglass_empty,
    BusinessCapacityKind.practitioner => Icons.self_improvement,
    BusinessCapacityKind.billing => Icons.receipt_long_outlined,
    BusinessCapacityKind.guest => Icons.confirmation_number_outlined,
    BusinessCapacityKind.unknown => Icons.help_outline,
  };
}
