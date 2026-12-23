// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The answers of the period check the tests share, in the shape the server gives them (period_check_v1).
import 'package:deskilo/features/money/domain/period_check.dart';

/// A part without a difference.
Map<String, Object?> cleanPart([Map<String, Object?> more = const {}]) => {
  'state': 'clean',
  'differences': const <Object?>[],
  'known': const <Object?>[],
  ...more,
};

/// A part with [differences].
Map<String, Object?> differentPart(
  List<Map<String, Object?>> differences, {
  List<Map<String, Object?>> known = const [],
}) => {'state': 'differences', 'differences': differences, 'known': known};

/// A part that could not be read, with the server's own [code] and English sentence.
Map<String, Object?> unavailablePart(String code) => {
  'state': 'unavailable',
  'reason': 'an English sentence of the server',
  'code': code,
};

/// Customer balances that add up: 100.00 at the start, 50.00 invoiced, 30.00 paid, 120.00 at the end, and 20.00 received
/// and not used yet.
Map<String, Object?> balancesPart() => cleanPart({
  'reconstructed_before': false,
  'currencies': [
    {
      'currency': 'EUR',
      'opening_cents': 10000,
      'movements': {'invoiced': 5000, 'paid': -3000, 'voided': 0},
      'closing_cents': 12000,
      'unspent': {
        'opening_cents': 0,
        'movements': {'received': 2000, 'applied': 0},
        'closing_cents': 2000,
      },
    },
  ],
});

/// A document that was in no file yet.
Map<String, Object?> neverSent(String id) => {
  'reason': 'never_exported',
  'document_id': id,
  'number': 'F-$id',
  'changed_at': '2026-05-04T10:00:00Z',
  'exported_at': null,
};

/// A document that changed after its file.
Map<String, Object?> changedAfter(String id) => {
  'reason': 'changed_after_export',
  'document_id': id,
  'number': 'F-$id',
  'changed_at': '2026-05-20T10:00:00Z',
  'exported_at': '2026-05-10T10:00:00Z',
};

/// A payment a provider took that no customer account has.
Map<String, Object?> captured(String id) => {
  'reason': 'captured_not_credited',
  'payment_id': id,
  'customer_id': 'm1',
  'provider': 'Stripe',
  'reference': 'pi_$id',
  'currency': 'EUR',
  'amount_cents': 4500,
  'started_at': '2026-05-12T10:00:00Z',
};

/// The whole answer: all five parts clean but for the ones given.
Map<String, Object?> periodAnswer({
  String? state,
  Map<String, Object?>? receivables,
  Map<String, Object?>? postings,
  Map<String, Object?>? provider,
  Map<String, Object?>? checks,
  Map<String, Object?>? exports,
  String digest = 'd1',
  String readAt = '2026-06-02T08:00:00Z',
}) {
  final parts = {
    'receivables': receivables ?? balancesPart(),
    'postings': postings ?? cleanPart(),
    'provider': provider ?? cleanPart(),
    'checks': checks ?? cleanPart(),
    'exports': exports ?? cleanPart({'last_export_at': '2026-06-01T08:00:00Z'}),
  };
  final states = {for (final p in parts.values) p['state']};
  return {
    'workspace_id': 'ws-1',
    'issuer_site_id': 's1',
    'from': '2026-05-01',
    'to': '2026-05-31',
    'time_zone': 'Europe/Paris',
    'state':
        state ??
        (states.contains('unavailable')
            ? 'unavailable'
            : states.length == 1
            ? 'clean'
            : 'differences'),
    ...parts,
    'digest': digest,
    'read_at': readAt,
  };
}

/// Answers each question with the next of [answers], the last one again after that; null is a server that gave up.
/// Remembers what it was asked.
class ScriptedPeriodCheck implements PeriodCheckReader {
  ScriptedPeriodCheck(this.answers);

  final List<Map<String, Object?>?> answers;
  final asked =
      <({String workspaceId, String siteId, DateTime from, DateTime to})>[];

  @override
  Future<PeriodCheck> read(
    String workspaceId,
    String issuerSiteId,
    DateTime from,
    DateTime to,
  ) async {
    asked.add((
      workspaceId: workspaceId,
      siteId: issuerSiteId,
      from: from,
      to: to,
    ));
    final answer =
        answers[asked.length > answers.length
            ? answers.length - 1
            : asked.length - 1];
    return answer == null
        ? throw StateError('the server gave up')
        : PeriodCheck.fromJson(answer);
  }
}
