// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The setup guide's invoice look: one of the shipped looks becomes the
// invoice's own bands. The rest of the designs (the other documents, the
// layouts, the texts, the address window) stays as it is stored.
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../domain/design_part.dart';
import '../domain/invoice_pdf_template.dart';
import 'save_designs.dart';

part 'save_invoice_look.g.dart';

/// Makes a shipped look the invoice's own design.
class SaveInvoiceLook {
  const SaveInvoiceLook(this._save);
  final SaveDesigns _save;

  /// The part of the designs a look is written into: the invoice in the default language.
  static const invoice = DesignPart.document('', 'invoice');

  /// Stores [look] as the invoice's bands, while the invoice is still what the
  /// guide showed ([opened]). Throws a ValuesChangedMeanwhile when somebody
  /// changed it since, and whatever the repository throws.
  Future<void> apply(String workspaceId, ReportBands look, {required InvoicePdfTemplate opened}) => _save(
    workspaceId,
    DesignEdit(opened: opened, parts: {invoice}, change: (stored) => stored.copyWith(invoice: look)),
  );
}

/// The setup guide's write of the invoice look.
@riverpod
SaveInvoiceLook saveInvoiceLook(Ref ref) =>
    SaveInvoiceLook(ref.watch(saveDesignsProvider));
