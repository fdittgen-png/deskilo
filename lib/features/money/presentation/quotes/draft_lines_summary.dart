// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4817, #4795 -- the live summary of a quote's or an order's editor: each line as entered with what it comes to, and
// their sum before VAT; a line not yet a number is left out of the sum, which is then not shown. Beside the form at
// the desk (LongTaskPage), after the fields on a phone. One summary for both editors: the amounts themselves are worked
// out by the server when the document is sent or confirmed, which [note] says.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../domain/standalone_line.dart';
import '../../providers/credit_providers.dart' show businessChargesVatProvider;
import '../standalone/document_composer.dart';
import 'quote_text.dart';

/// What the lines of [draft] come to while they are edited. Keys are `<keyPrefix>-line-amount-<i>` and
/// `<keyPrefix>-net-so-far`; [note] (keyed [noteKey]) closes it.
class DraftLinesSummary extends ConsumerWidget {
  const DraftLinesSummary({
    super.key,
    required this.draft,
    required this.keyPrefix,
    required this.note,
    required this.noteKey,
  });

  final CommercialDocumentDraft draft;
  final String keyPrefix;
  final String note;
  final ValueKey<String> noteKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final currency = format.currencyCode;
    final lines = <StandaloneLine>[];
    final charges = <StandaloneLine>[];
    for (final (i, line) in draft.toLines(context).indexed) {
      if (i >= draft.lines.length) {
        charges.add(line);
      } else if (!draft.lines[i].isUntouched) {
        lines.add(line);
      }
    }
    // the charges are no lines to a person, but they are part of what the document comes to
    final nets = [for (final line in [...lines, ...charges]) quoteLineNetMinor(line, currency)]; // #4938 the currency's own decimals
    final theme = Theme.of(context);
    return Card.outlined(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: AppSpacing.mdAll,
        child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.sm,
      children: [
        Row(children: [
          Icon(Icons.receipt_long_outlined, color: theme.colorScheme.primary),
          const SizedBox(width: AppSpacing.sm),
          Expanded(child: Text(l10n.standaloneInvoiceLines, style: theme.textTheme.titleMedium)),
          Text('${lines.length}', style: theme.textTheme.titleMedium),
        ]),
        const Divider(),
        for (final (i, line) in lines.indexed)
          if (nets[i] case final net?)
            Text(
              l10n.quoteLineComesTo(
                l10n.quoteLineWithDetail(line.description, quoteLineText(l10n, format, line, currency)),
                format.money(net, currency: currency),
              ),
              key: ValueKey('$keyPrefix-line-amount-$i'),
            ),
        if (lines.isNotEmpty && !nets.contains(null))
          Text(
            draftSumText(
              l10n,
              format.money(nets.fold<int>(0, (a, b) => a + b!), currency: currency),
              chargesVat: ref.watch(businessChargesVatProvider),
            ),
            key: ValueKey('$keyPrefix-net-so-far'),
            style: theme.textTheme.titleLarge?.copyWith(color: theme.colorScheme.primary),
            textAlign: TextAlign.end,
          )
        else
          Text(l10n.draftTotalOpen, key: ValueKey('$keyPrefix-total-open'), textAlign: TextAlign.end),
        const Divider(),
        Text(note, key: noteKey, style: theme.textTheme.bodySmall),
      ],
        ),
      ),
    );
  }
}
