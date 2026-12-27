// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The charge codes of a business kept in memory, for the Demo and the tests.
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../core/codes/dk_code.dart';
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

  /// An error the next save raises, once.
  Object? failNext;

  /// As the server: a code is changed at the revision it was read, and its word belongs to one charge.
  @override
  Future<ChargeCode> save(String workspaceId, ChargeCode code, {required String requestId}) async {
    final failure = failNext;
    failNext = null;
    if (failure != null) Error.throwWithStackTrace(failure, StackTrace.current);
    final had = codes.where((c) => c.id == code.id && code.id != null).firstOrNull;
    if (code.id != null && had?.revision != code.revision) {
      throw const PostgrestException(message: 'refused', code: DkCode.dkq02);
    }
    if (codes.any((c) => c != had && c.code.toLowerCase() == code.code.toLowerCase())) {
      throw const PostgrestException(message: 'refused', code: DkCode.dkq06, details: 'code_taken');
    }
    final saved = ChargeCode(
      id: had?.id ?? 'charge-${codes.length + 1}',
      revision: (had?.revision ?? 0) + 1,
      code: code.code,
      label: code.label,
      vatRateId: code.vatRateId,
      goesWith: code.lineGoesWith ?? ChargeGoesWith.goods,
      auto: code.auto,
      amountMinor: code.amountMinor,
      freeFromMinor: code.freeFromMinor,
      active: code.active,
    );
    codes = [for (final c in codes) if (c == had) saved else c, if (had == null) saved];
    return saved;
  }
}
