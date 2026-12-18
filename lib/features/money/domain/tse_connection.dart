// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4369 -- a German business's connection to its cloud TSE (fiskaly SIGN DE): what the app shows of it -- whether it is
// made, its TSS, test or live, which secrets are set (never their values), its tills' clients and the outages still
// open -- and the owner's two acts, connecting and disconnecting. The secrets go to the server once and never come back.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

// #4370 -- the TSE's tax export and registration facts
export 'dsfinvk/dsfinvk_port.dart';

/// The TSS's environment: a test TSS or the live one.
enum TseEnvironment {
  test('test'),
  live('live');

  const TseEnvironment(this.wire);

  final String wire;

  /// The environment [wire] names; null for one this app does not know (it is never read as test or live).
  static TseEnvironment? of(String? wire) {
    for (final e in values) {
      if (e.wire == wire) return e;
    }
    return null;
  }
}

/// The connection as the server tells it (`counter_tse_status_v1`).
class TseStatus {
  const TseStatus({
    required this.connected,
    this.tssId = '',
    this.environment,
    this.secretsSet = const [],
    this.clients = 0,
    this.openOutages = 0,
  });

  final bool connected;
  final String tssId;
  /// Null when not connected, or when the server names an environment this app does not know.
  final TseEnvironment? environment;

  /// The names of the secrets the server keeps (`api_key`, `api_secret`, `admin_pin`).
  final List<String> secretsSet;

  /// The tills whose client is registered at the TSE.
  final int clients;

  /// The tills whose TSE is out right now (AEAO zu § 146a Nr. 1.14).
  final int openOutages;

  bool get complete => TseSecret.values.every((s) => secretsSet.contains(s.wire));

  factory TseStatus.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'counter_tse_status');
    if (!r.boolOr('connected', fallback: false)) {
      return const TseStatus(connected: false);
    }
    return TseStatus(
      connected: true,
      tssId: r.stringOr('tss_id'),
      environment: TseEnvironment.of(r.stringOrNull('environment')),
      secretsSet: [for (final s in r.listOrAbsent('secrets_set')) '$s'],
      clients: r.intOrNull('clients') ?? 0,
      openOutages: r.intOrNull('open_outages') ?? 0,
    );
  }
}

/// The secrets a connection needs, each by the name the server keeps it under.
enum TseSecret {
  apiKey('api_key'),
  apiSecret('api_secret'),
  adminPin('admin_pin');

  const TseSecret(this.wire);

  final String wire;
}

abstract interface class TseConnectionPort {
  Future<TseStatus> status(String workspaceId);

  /// The owner connects the TSS [tssId]; a blank secret keeps the one already set.
  Future<TseStatus> connect(
    String workspaceId, {
    required String tssId,
    required TseEnvironment environment,
    required Map<String, String> secrets,
  });

  /// The owner disconnects: the secrets leave the server; what was signed stays.
  Future<TseStatus> disconnect(String workspaceId);
}
