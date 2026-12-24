// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Stating the VAT of an approved bill, and asking which bills a return leaves out before it is filed.
import '../../../core/ids/request_id.dart';
import '../domain/purchase_tax_repository.dart';

/// Sends what a person states of one document; the same words sent again are the same request.
class StatePurchaseTax {
  StatePurchaseTax(this._taxes);

  final PurchaseTaxRepository _taxes;
  var _requestId = newRequestId();
  ({String workspaceId, String purchaseId, DateTime? date, List<PurchaseTaxStatement> lines})? _attempted;

  /// States [lines] and, for a document without one, its [date]. An attempt that says what the one before it said is sent
  /// under the same id, so the server answers it once; any other word makes it a new request.
  Future<void> call(String workspaceId, String purchaseId, List<PurchaseTaxStatement> lines, {DateTime? date}) async {
    final before = _attempted;
    // Compared by value: the text of a record is not defined in a release build. The lines are copied, as the caller may
    // change its own list before the next attempt.
    final same =
        before != null &&
        (before.workspaceId, before.purchaseId, before.date) == (workspaceId, purchaseId, date) &&
        before.lines.length == lines.length &&
        lines.indexed.every((line) => before.lines[line.$1] == line.$2);
    if (before != null && !same) _requestId = newRequestId();
    _attempted = (workspaceId: workspaceId, purchaseId: purchaseId, date: date, lines: List.of(lines));
    await _taxes.stateTax(workspaceId, purchaseId, lines: lines, requestId: _requestId, originalDate: date);
  }

  /// The bills the return of [start] to [end] leaves out, read now.
  Future<List<VatLeftOut>> leftOut(String workspaceId, DateTime start, DateTime end) => _taxes.leftOut(workspaceId, start, end);
}
