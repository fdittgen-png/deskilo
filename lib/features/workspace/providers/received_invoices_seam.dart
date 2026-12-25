// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The originals of the received invoices for the export of a business. They belong to money; the app plugs them in
// (receivedInvoicesFromApp), so the export asks for them without knowing money's inbox.
import 'package:flutter_riverpod/flutter_riverpod.dart' show Provider;

import '../../../l10n/app_localizations.dart';
import '../domain/workspace_export_bundle.dart';

/// Reads every original of a business; what cannot be read is named in the given words and never thrown. Without a reader
/// plugged in it refuses: an export must not pass for whole while a part of it was never asked for.
final receivedInvoicesForExportProvider = Provider<
  Future<ReceivedInvoicesExport> Function(String workspaceId, AppLocalizations l10n)
>(
  (_) => throw UnimplementedError('receivedInvoicesFromApp is not plugged in'),
);
