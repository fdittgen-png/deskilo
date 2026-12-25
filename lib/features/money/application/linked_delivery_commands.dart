// SPDX-License-Identifier: AGPL-3.0-or-later
import '../../../core/ids/request_id.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/linked_invoice_delivery.dart';

/// One issued invoice on its way to the business its customer is: under one request, however often it is sent.
class LinkedParcel {
  /// The invoice [invoiceId] for [business], under a request of its own.
  LinkedParcel(this.invoiceId, this.business);

  final String invoiceId;
  final String business;
  final String requestId = newRequestId();

  /// What became of it; unanswered until the server said something.
  LinkedDeliveryState state = LinkedDeliveryState.unanswered;
}

/// Sends issued invoices to linked businesses, and remembers those whose answer did not come.
class LinkedDeliveryCommands {
  /// Sends through [_repository].
  LinkedDeliveryCommands(this._repository);

  final LinkedInvoiceRepository _repository;

  /// The parcels sent without an answer, by invoice.
  final Map<String, LinkedParcel> _unanswered = {};

  /// The invoice [invoiceId] to send to [business]: the parcel that has no answer yet, else a new one. So an invoice sent
  /// again goes under the same request, wherever it is sent from.
  LinkedParcel parcelOf(String invoiceId, String business) => _unanswered[invoiceId] ?? LinkedParcel(invoiceId, business);

  /// Sends those of [parcels] that have no answer yet, in turn; one that fails stops none.
  Future<void> send(List<LinkedParcel> parcels) async {
    for (final p in parcels.where((p) => p.state == LinkedDeliveryState.unanswered)) {
      _unanswered[p.invoiceId] = p;
      try {
        p.state = await _repository.deliver(p.invoiceId, p.requestId);
        if (p.state != LinkedDeliveryState.unanswered) _unanswered.remove(p.invoiceId);
      } on Object catch (e, st) {
        TraceLogger.instance.error('money', 'linked invoice not delivered', error: e, stackTrace: st);
      }
    }
  }
}
