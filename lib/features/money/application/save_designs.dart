// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The one place that writes the designs of a business's documents. They are
// one stored value, so whoever changes a part of it writes all of it: the
// value is read again right before, and only the change goes on top.
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../domain/invoice_pdf_template.dart';
import '../domain/report_template_repository.dart';
import '../providers/money_queries_providers.dart';

part 'save_designs.g.dart';

/// What a person changed: makes of the [stored] designs the ones to store, and
/// touches nothing else in them.
typedef DesignChange = InvoicePdfTemplate Function(InvoicePdfTemplate stored);

/// Writes changes of the designs over what is stored now, not over what a page
/// read when it opened.
class SaveDesigns {
  const SaveDesigns(this._templates);
  final ReportTemplateRepository _templates;

  /// Stores the designs of [workspaceId] with [change] applied. A change that
  /// answers the value it was given writes nothing. When the value cannot be
  /// read nothing is written either; it throws whatever the repository throws.
  Future<void> call(String workspaceId, DesignChange change) async {
    final stored = await _templates.fetchInvoicePdfTemplate(workspaceId);
    final next = change(stored);
    if (identical(next, stored)) return;
    await _templates.setInvoicePdfTemplate(workspaceId, next);
  }
}

/// The write every page uses that changes a design.
@riverpod
SaveDesigns saveDesigns(Ref ref) => SaveDesigns(ref.watch(reportTemplateRepositoryProvider));
