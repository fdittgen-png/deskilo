// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where an action on an invoice starts: the page may show an invented customer, the action works on the true invoice.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/privacy/recording_providers.dart';
import '../../../core/trace/guarded.dart';
import '../providers/invoice_book_providers.dart';
import '../providers/recorded_invoices.dart';

/// The start of an action on what a page shows, with that page's context.
class SentInvoice {
  /// Errors are told on [context]; the invoices are read with [ref].
  const SentInvoice(this.context, this.ref);

  /// The page the action was started from.
  final BuildContext context;

  /// The reads of that page.
  final WidgetRef ref;

  /// The invoice behind [shown] as the server sent it; null once the person was told that it could not be read, or
  /// when the page is gone: the action then ends there.
  Future<Invoice?> of(Invoice shown) async => (await all([shown]))?.single;

  /// As [of], for the invoices an export is made from.
  Future<List<Invoice>?> all(List<Invoice> shown) async {
    // without a recording the shown invoices are the ones the server sent
    if (!ref.read(recordingPrivacyProvider)) return shown;
    List<Invoice>? sent;
    await runGuarded(
      context,
      domain: 'money',
      message: 'the invoice behind a page was not read',
      errorText: context.l10n.readStateFailed,
      action: () async {
        final archive = {for (final i in await ref.read(invoicesProvider.future)) i.id: i};
        // one that is not there stops the action: a document never carries an invented name
        sent = [for (final i in shown) archive[i.id] ?? (throw InvoiceNotInArchive(i.id))];
      },
    );
    return context.mounted ? sent : null;
  }
}
