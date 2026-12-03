// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4369 -- the Demo's TSE, for the German till: it signs each sale as fiskaly would answer (a transaction number, its
// start and end, a signature counter, a signature, the serial numbers and the QR code's data), and when [out] it fails
// as a TSE out of reach does: the sale is final with its outage, and the receipt prints it (AEAO zu § 146a Nr. 1.14).
// The values are made up; nothing leaves the Demo.
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

/// How long the Demo's TSE takes from a transaction's start to its finish.
const demoTseSigningTime = Duration(seconds: 2);

/// The Demo's TSE for a till in [country]: where the TSE is offered (the feature's countries); null elsewhere.
DemoTseSigner? demoTseSignerFor(String? country) {
  final where = featureManifest[WorkspaceFeature.counterTseDe]?.availableIn;
  final known = (country ?? '').trim().isNotEmpty;
  return where != null && known && featureAvailableIn(where, country)
      ? DemoTseSigner()
      : null;
}

/// The Demo's TSE: the block a finalize freezes, `signed` or `failed`.
class DemoTseSigner {
  DemoTseSigner({
    this.tssSerial = 'demo-tss-0001',
    this.clientSerial = 'demo-till-1',
  });

  final String tssSerial;
  final String clientSerial;

  /// The TSE is out of reach: the next sales are final with their outage.
  bool out = false;

  int _transactions = 0;
  int _signatures = 0;

  /// The block of the sale [number] finalized at [at] for [grossMinor] in [currency] (its amount on the QR code).
  Map<String, Object?> sign({
    required String number,
    required DateTime at,
    required int grossMinor,
    required String currency,
  }) {
    final tx = 'demo-tse-$number';
    if (out) return {'state': 'failed', 'tx_id': tx, 'failure': 'unreachable'};
    final n = ++_transactions;
    _signatures += 2; // the start and the finish are each signed
    final start = at.toUtc().subtract(demoTseSigningTime);
    final end = at.toUtc();
    final amount = minorToText(grossMinor, currency);
    return {
      'state': 'signed',
      'tx_id': tx,
      'number': n,
      'time_start': start.toIso8601String(),
      'time_end': end.toIso8601String(),
      'signature': 'REVNTy1TSUdOQVRVUkUt$n',
      'signature_counter': _signatures,
      'algorithm': 'ecdsa-plain-SHA256',
      'public_key': 'REVNTy1LRVk=',
      'tss_serial_number': tssSerial,
      'client_serial_number': clientSerial,
      'qr_code_data':
          'V0;$clientSerial;Kassenbeleg-V1;Beleg^${amount}_0.00_0.00_0.00_0.00^$amount:Bar;$n;$_signatures;'
          '${start.toIso8601String()};${end.toIso8601String()};ecdsa-plain-SHA256;unixTime;'
          'REVNTy1TSUdOQVRVUkUt$n;REVNTy1LRVk=',
    };
  }
}
