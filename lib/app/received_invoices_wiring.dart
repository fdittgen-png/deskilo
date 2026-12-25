// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The originals of the received invoices, read by money, given to the export of a business.
import 'package:flutter_riverpod/misc.dart' show Override;

import '../features/money/application/einvoice_originals.dart';
import '../features/money/providers/einvoice_inbox_providers.dart';
import '../features/workspace/domain/workspace_export_bundle.dart';
import '../features/workspace/domain/workspace_feature.dart';
import '../features/workspace/providers/received_invoices_seam.dart';
import '../features/workspace/providers/workspace_providers.dart';
import '../l10n/app_localizations.dart';

/// Plugs money's reader into the export.
final Override receivedInvoicesFromApp = receivedInvoicesForExportProvider.overrideWith(
  (ref) => (workspaceId, l10n) async {
    // the answer of the business, not the defaults that stand while it loads
    final features = await ref.read(enabledFeaturesProvider.future);
    final receives = features.contains(WorkspaceFeature.einvoiceCustomerDelivery);
    final read = await ref.read(eInvoiceOriginalsProvider).readAll(workspaceId);
    return ReceivedInvoicesExport(
      files: [for (final f in read.files) (path: f.name, bytes: f.bytes)],
      notRead: [
        for (final (:name, :reason) in read.missing)
          (path: '$receivedInvoicesFolder$name', reason: reason.key, words: _wordsOf(reason, l10n)),
      ],
      // where nobody receives e-invoices, a server that cannot hand them out yet keeps nothing back
      sayMissing: read.missing.any((m) => receives || m.reason != MissingOriginal.notYet),
    );
  },
);

/// The sentence of a [reason].
String _wordsOf(MissingOriginal reason, AppLocalizations l10n) => switch (reason) {
  MissingOriginal.notRead => l10n.workspaceExportOriginalsNotRead,
  MissingOriginal.gone => l10n.workspaceExportOriginalsGone,
  MissingOriginal.empty => l10n.workspaceExportOriginalsEmpty,
  MissingOriginal.listNotRead => l10n.workspaceExportOriginalsListNotRead,
  MissingOriginal.notYet => l10n.workspaceExportOriginalsNotYet,
};
