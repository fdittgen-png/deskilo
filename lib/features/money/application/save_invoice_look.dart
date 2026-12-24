// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The setup guide's invoice look: one of the shipped looks becomes the
// invoice's own bands. The rest of the designs (the other documents, the
// layouts, the texts, the address window) stays as it is stored.
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../domain/invoice_pdf_template.dart';
import 'save_designs.dart';

part 'save_invoice_look.g.dart';

/// Makes a shipped look the invoice's own design.
class SaveInvoiceLook {
  const SaveInvoiceLook(this._save);
  final SaveDesigns _save;

  /// Stores [look] as the invoice's bands. Throws whatever the repository
  /// throws.
  Future<void> apply(String workspaceId, ReportBands look) =>
      _save(workspaceId, (stored) => stored.copyWith(invoice: look));
}

/// The setup guide's write of the invoice look.
@riverpod
SaveInvoiceLook saveInvoiceLook(Ref ref) =>
    SaveInvoiceLook(ref.watch(saveDesignsProvider));
