// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/invoice_report.dart';
import '../providers/money_workspace_seam.dart' show currentWorkspaceProvider;
import 'business_shown.dart';
import 'report_image_resolve.dart';
import 'report_layout_actions.dart' show layoutImage;

/// The pictures of one document, which it asks for while it is drawn: long
/// after its action began, and the library answers for the business shown then.
///
/// Made as the action begins, it notes the business. Asked while another one is
/// shown it stops the action ([stopUnlessShown]): a document never carries the
/// logo of another business. A preview on a page reads the library itself.
class DocumentPictures {
  /// [of] is the business the document's record belongs to; without a record
  /// that says so it is the one shown now.
  DocumentPictures(this.ref, {String? of})
    : _business = of ?? ref.read(currentWorkspaceProvider).value?.id;

  /// The reads of the page the document was started from.
  final WidgetRef ref;
  final String? _business;

  /// The picture a layout calls [name]; null where the library has none.
  Future<Uint8List?> named(String name) => _whileShown(() => layoutImage(ref, name));

  /// Every picture [report]'s bands name, beside the [prepared] ones; a read
  /// that fails fails the document when [strict].
  Future<Map<String, Uint8List>> inBands(
    InvoiceReport? report, {
    bool strict = false,
    Map<String, Uint8List> prepared = const {},
  }) => _whileShown(() => resolveReportImages(ref, report, strict: strict, prepared: prepared));

  /// What [read] answers, asked and answered while the business is shown.
  Future<T> _whileShown<T>(Future<T> Function() read) async {
    final business = _business;
    if (business != null) stopUnlessShown(ref, business);
    final answer = await read();
    if (business != null) stopUnlessShown(ref, business);
    return answer;
  }
}
