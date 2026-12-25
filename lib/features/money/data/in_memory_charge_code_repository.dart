// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The charge codes of a business kept in memory, for the Demo and the tests.
import '../domain/charge_code.dart';

/// Holds [codes]; a save replaces the code of the same word.
class InMemoryChargeCodes implements ChargeCodeRepository {
  InMemoryChargeCodes(this.codes);

  /// The two codes the Demo knows: freight that comes by itself, and packing a person adds.
  InMemoryChargeCodes.starter()
    : codes = const [
        ChargeCode(id: 'charge-freight', revision: 1, code: 'FREIGHT', label: 'Freight', auto: true, amountMinor: 1500, freeFromMinor: 50000),
        ChargeCode(id: 'charge-packing', revision: 1, code: 'PACKING', label: 'Packing', amountMinor: 500),
      ];

  List<ChargeCode> codes;

  @override
  Future<List<ChargeCode>> list(String workspaceId) async => codes;

  @override
  Future<ChargeCode> save(String workspaceId, ChargeCode code, {required String requestId}) async {
    codes = [for (final c in codes) if (c.code != code.code) c, code];
    return code;
  }
}
