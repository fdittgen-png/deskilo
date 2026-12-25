// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The arrived documents on their way into the inbox: each is fetched, read by the same parser as an upload, and filed.
// Whether one belongs there is the server's decision; nothing is posted, approved or paid here.
import 'dart:convert';
import 'dart:typed_data';

import '../../../core/trace/trace_logger.dart';
import '../domain/einvoice_delivery.dart';
import '../domain/inbound_einvoice.dart';

/// Files what the platform handed over and what a person uploads as a PDF.
class EInvoiceArrivals {
  const EInvoiceArrivals(this._repository);

  final EInvoiceDeliveryRepository _repository;

  /// Files every waiting document of the business, one after the other, and answers whether any of them stands
  /// differently now. One that fails is left waiting for the next time and does not stop the others. [goOn] is asked
  /// before each: whoever left the page starts no further one.
  Future<bool> fileWaiting(String workspaceId, {required bool Function() goOn}) async {
    var changed = false;
    for (final delivery in await _repository.fetchDeliveries(workspaceId)) {
      if (delivery.state != DeliveryState.waiting) continue;
      if (!goOn()) break;
      try {
        await _file(delivery.id, allTheSame: false);
        changed = true;
      } on Object catch (e, st) {
        TraceLogger.instance.warn('money', 'an arrived e-invoice was not filed', error: e, stackTrace: st);
      }
    }
    return changed;
  }

  /// Hands the PDF [bytes] over for the business and files it at once when it waits, so that the answer says what became of
  /// it. One that is in the inbox already answers as filed because it is already here; one whose filing fails is with the
  /// server and stays waiting for the next opening. A PDF the server would refuse for its length is not sent.
  Future<EInvoiceUploadAnswer> upload(
    String workspaceId, {
    required String fileName,
    required Uint8List bytes,
  }) async {
    if (bytes.length > eInvoiceUploadMaxBytes) return const EInvoiceUploadRefused(EInvoiceUploadRefusal.tooLarge);
    final answer = await _repository.uploadPdf(workspaceId, fileName: fileName, bytes: bytes);
    if (answer is! EInvoiceUploadStored) return answer;
    switch (answer.outcome.state) {
      case DeliveryState.filed:
        return EInvoiceUploadStored(answer.deliveryId, (
          state: DeliveryState.filed,
          reason: DeliveryReason.alreadyHere,
        ));
      case DeliveryState.waiting:
        try {
          return EInvoiceUploadStored(answer.deliveryId, await _file(answer.deliveryId, allTheSame: false));
        } on Object catch (e, st) {
          TraceLogger.instance.warn('money', 'an uploaded e-invoice was not filed', error: e, stackTrace: st);
          return answer;
        }
      case _:
        return answer;
    }
  }

  /// Files a document that was set aside, for a person who looked at it.
  Future<DeliveryOutcome> fileAllTheSame(String deliveryId) => _file(deliveryId, allTheSame: true);

  /// The original of a document, to look at.
  Future<EInvoiceDeliveryFile> original(String deliveryId) => _repository.fetchDeliveryFile(deliveryId);

  /// Reads one document and files it, or says why it cannot be read.
  Future<DeliveryOutcome> _file(String deliveryId, {required bool allTheSame}) async {
    final InboundEInvoice parsed;
    try {
      parsed = parseInboundEInvoice(_xmlOf(await _repository.fetchDeliveryFile(deliveryId)));
    } on InboundEInvoiceException catch (e, st) {
      TraceLogger.instance.warn(
        'money',
        'arrived e-invoice unreadable: ${e.problem.name} ${e.field}',
        error: e,
        stackTrace: st,
      );
      return _repository.markDeliveryUnreadable(deliveryId, DeliveryReason.ofProblem(e.problem));
    }
    return _repository.fileDelivery(deliveryId, parsed, allTheSame: allTheSame);
  }

  /// The invoice's data: what came with a PDF, or the XML itself in the encoding its first line names. Only what is
  /// read of it goes back; the text that is kept is the server's own.
  static String _xmlOf(EInvoiceDeliveryFile file) {
    if (file.sourceXml case final data?) return data;
    final bytes = file.bytes;
    if (bytes == null || file.isPdf) throw const InboundEInvoiceException(InboundEInvoiceProblem.notXml);
    final firstLine = latin1.decode(bytes.take(200).toList());
    final latin = RegExp(r'''^<\?xml[^>]*\sencoding\s*=\s*["']iso-8859-1["']''', caseSensitive: false).hasMatch(firstLine);
    // a letter that is broken does not keep the numbers from being read; the server judges the encoding
    return latin ? latin1.decode(bytes) : utf8.decode(bytes, allowMalformed: true);
  }
}
