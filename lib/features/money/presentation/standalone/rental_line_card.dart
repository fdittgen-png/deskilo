// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The line of a rental on a document being composed. The server writes it from the rental's charge, so it is read here
// and can only be removed. It belongs to one customer: another customer of the document takes it off.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../domain/invoice_line_text.dart' show rentalLineText;
import '../../domain/standalone_invoice.dart';
import '../../providers/money_providers.dart' show invoicingBusinessProvider;
import '../quotes/quote_text.dart' show quoteLineText;
import '../report_strings_l10n.dart' show reportStringsOf;
import 'document_composer.dart';

/// What a document does with its rentals when its customer changes.
extension RentalLines on CommercialDocumentDraft {
  /// Takes the rentals off when [customer] is not the document's customer, and keeps how many they were.
  void takeRentalsOff(String? customer) {
    if (customer == subject) return;
    final rentals = lines.where((line) => line.rental != null).toList();
    rentalsTakenOff = rentals.length;
    for (final line in rentals) {
      removeLine(lines.indexOf(line));
    }
  }
}

/// The place, day and hours of a rental line in the person's language; the text the server wrote when the facts cannot
/// be read.
String _rentalLineWords(BuildContext context, {required Map<String, Object?>? facts, required String written}) =>
    rentalLineText(reportStringsOf(context.l10n, formatLocale: appFormatOf(context).locale), facts) ?? written;

/// One rental on the document: what it bills, without fields, and the way to take it off.
class RentalLineCard extends ConsumerWidget {
  const RentalLineCard({
    super.key,
    required this.index,
    required this.line,
    required this.enabled,
    required this.onRemove,
  });

  /// The position of the line on the document, from zero.
  final int index;
  final StandaloneLine line;
  final bool enabled;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final currency = ref.watch(invoicingBusinessProvider.select((b) => b.currency));
    return Card.outlined(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Padding(
        padding: AppSpacing.mdAll,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${l.standaloneInvoiceLines} · ${index + 1}',
                    style: theme.textTheme.labelLarge?.copyWith(color: theme.colorScheme.primary),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    _rentalLineWords(context, facts: line.textFacts, written: line.description),
                    key: ValueKey('rental-line-$index-text'),
                  ),
                  Text(quoteLineText(l, appFormatOf(context), line, currency), key: ValueKey('rental-line-$index-price')),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    l.rentalLineHint,
                    style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            IconButton(
              key: ValueKey('rental-line-$index-remove'),
              tooltip: l.standaloneInvoiceRemoveLine,
              icon: const Icon(Icons.delete_outline),
              onPressed: enabled ? onRemove : null,
            ),
          ],
        ),
      ),
    );
  }
}

/// Says that a change of the customer took [count] rentals off the document.
class RentalsTakenOffNote extends StatelessWidget {
  const RentalsTakenOffNote({super.key, required this.count});

  final int count;

  @override
  Widget build(BuildContext context) => InlineBanner(
    key: const ValueKey('rentals-taken-off'),
    icon: Icons.info_outline,
    text: context.l10n.rentalLinesTakenOff(count),
  );
}
