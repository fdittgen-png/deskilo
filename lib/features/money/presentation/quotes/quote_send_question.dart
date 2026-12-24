// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/open_modal.dart';
import '../../domain/customer_quote.dart';
import 'quote_text.dart';

/// Whether the person sends [draft] as last saved, having read the lines that go out.
Future<bool> askQuoteSend(BuildContext context, QuoteRevision draft) async {
  final l10n = context.l10n;
  final format = appFormatOf(context);
  final currency = draft.totals?.currency ?? format.currencyCode;
  final yes = await showAppDialog<bool>(
    context: context,
    builder: (dialog) => AlertDialog(
      key: const ValueKey('quote-send-question'),
      scrollable: true,
      title: Text(l10n.quoteSendSavedTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.quoteSendSavedBody),
          for (final line in draft.lines)
            Text(l10n.quoteLineWithDetail(line.description, quoteLineText(l10n, format, line, currency))),
        ],
      ),
      actions: [
        TextButton(
          key: const ValueKey('quote-send-cancel'),
          onPressed: () => Navigator.of(dialog).pop(false),
          child: Text(MaterialLocalizations.of(dialog).cancelButtonLabel),
        ),
        FilledButton(
          key: const ValueKey('quote-send-confirm'),
          onPressed: () => Navigator.of(dialog).pop(true),
          child: Text(l10n.quoteSend),
        ),
      ],
    ),
  );
  return yes ?? false;
}
