// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4369 -- what a German receipt carries of its TSE (AEAO zu § 146a Nr. 2.4.4): the transaction number, its start
// and end, the signature counter and value, the serial numbers of the TSE and of the till (its client), the QR
// code's data; or, during an outage (Nr. 1.14.2), the failure and no number. The values are kept as the TSE
// returned them: never rounded or cut.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

/// The TSE block of a frozen receipt (`tse`, migration 1067).
class CounterReceiptTse {
  const CounterReceiptTse({
    required this.signed,
    this.number,
    this.timeStart = '',
    this.timeEnd = '',
    this.signature = '',
    this.signatureCounter,
    this.algorithm = '',
    this.publicKey = '',
    this.tssSerial = '',
    this.clientSerial = '',
    this.qrCodeData = '',
    this.failure = '',
    this.outageStartedAt = '',
  });

  /// Signed by the TSE; false: the TSE failed and the receipt shows the outage.
  final bool signed;
  final int? number;

  /// As the TSE returned them (ISO 8601, with their offset); empty when none came.
  final String timeStart;
  final String timeEnd;
  final String signature;
  final int? signatureCounter;
  final String algorithm;
  final String publicKey;
  final String tssSerial;
  final String clientSerial;

  /// The DSFinV-K QR code's data (Nr. 2.4.5); empty when the TSE gave none.
  final String qrCodeData;

  /// Why the TSE failed; empty for a signed one.
  final String failure;

  /// #4932 -- when the outage this failure belongs to started, as the server recorded it; empty for a signed one.
  final String outageStartedAt;

  /// The block of [json], or null when the receipt carries none (outside Germany, or before 1067).
  static CounterReceiptTse? read(Object? json) {
    if (json is! Map || json.isEmpty) return null;
    final r = JsonReader.of(json, context: 'counter_receipt.tse');
    return CounterReceiptTse(
      signed: r.stringOrNull('state') == _signed,
      number: r.intOrNull('number'),
      timeStart: r.stringOrNull('time_start') ?? '',
      timeEnd: r.stringOrNull('time_end') ?? '',
      signature: r.stringOrNull('signature') ?? '',
      signatureCounter: r.intOrNull('signature_counter'),
      algorithm: r.stringOrNull('algorithm') ?? '',
      publicKey: r.stringOrNull('public_key') ?? '',
      tssSerial: r.stringOrNull('tss_serial_number') ?? '',
      clientSerial: r.stringOrNull('client_serial_number') ?? '',
      qrCodeData: r.stringOrNull('qr_code_data') ?? '',
      failure: r.stringOrNull('failure') ?? '',
      outageStartedAt: r.stringOrNull('outage_started_at') ?? '',
    );
  }
}

const _signed = 'signed';
