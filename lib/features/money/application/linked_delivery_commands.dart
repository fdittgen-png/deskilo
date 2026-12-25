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

/// Sends issued invoices to linked businesses.
class LinkedDeliveryCommands {
  /// Sends through [_repository].
  const LinkedDeliveryCommands(this._repository);

  final LinkedInvoiceRepository _repository;

  /// Sends those of [parcels] that have no answer yet, in turn; one that fails stops none.
  Future<void> send(List<LinkedParcel> parcels) async {
    for (final p in parcels.where((p) => p.state == LinkedDeliveryState.unanswered)) {
      try {
        p.state = await _repository.deliver(p.invoiceId, p.requestId);
      } on Object catch (e, st) {
        TraceLogger.instance.error('money', 'linked invoice not delivered', error: e, stackTrace: st);
      }
    }
  }
}
