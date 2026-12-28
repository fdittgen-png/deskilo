// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/backend/connected_installations.dart';
import '../../../core/backend/schema_version.dart' show isMissingFunction;
import '../domain/messenger.dart';

/// Going on in WhatsApp, asked of the server that holds the conversation.
mixin SupabaseWhatsappHandover {
  ConnectedInstallations get connections;

  /// The server's origin; '' is this one.
  String get source;

  /// See `MessengerRepository.whatsappHandover`.
  Future<WhatsappHandover?> whatsappHandover(MessageContextKind kind, String contextId, {List<String>? messages}) async {
    final Object? raw;
    try {
      raw = await connections.use(
        source,
        (client) => client.rpc<Object?>('whatsapp_handover_v1',
            params: {'p_kind': kind.targetWire, 'p_conversation': contextId, 'p_messages': ?messages}),
      );
    } on Object catch (e, st) {
      // An installation of before does not have the function: the way to WhatsApp is simply not there.
      if (e is PostgrestException && isMissingFunction(e)) return null;
      Error.throwWithStackTrace(e, st);
    }
    return raw is Map<String, Object?> ? WhatsappHandover.fromJson(raw) : null;
  }

  /// See `MessengerRepository.shareWhatsapp`.
  Future<void> shareWhatsapp(MessageContextKind kind, String contextId, {required bool on}) => connections.use(
        source,
        (client) => client.rpc<void>('whatsapp_share_v1',
            params: {'p_kind': kind.targetWire, 'p_conversation': contextId, 'p_on': on}),
      );

  /// See `MessengerRepository.whatsappShares`.
  Future<List<WhatsappShare>> whatsappShares() async {
    try {
      final rows = await connections.use(source, (client) => client.rpc<Object?>('my_whatsapp_shares_v1'));
      return [
        if (rows is List<Object?>)
          for (final row in rows)
            if (row is Map<String, Object?>) ?WhatsappShare.fromRow(row),
      ];
    } on Object catch (e, st) {
      // An installation of before shares with nobody.
      if (e is PostgrestException && isMissingFunction(e)) return const [];
      Error.throwWithStackTrace(e, st);
    }
  }

  /// See `MessengerRepository.endWhatsappShare`.
  Future<void> endWhatsappShare(String user) => connections.use(
        source,
        (client) => client.rpc<void>('whatsapp_share_end_v1', params: {'p_user': user}),
      );

  /// See `MessengerRepository.noteWhatsappHandover`.
  Future<void> noteWhatsappHandover(MessageContextKind kind, String contextId) => connections.use(
        source,
        (client) => client.rpc<void>('whatsapp_handover_note_v1',
            params: {'p_kind': kind.targetWire, 'p_conversation': contextId}),
      );

  /// See `MessengerRepository.askForWhatsapp`.
  Future<void> askForWhatsapp(MessageContextKind kind, String contextId, String body, {required String requestId}) =>
      connections.use(
        source,
        (client) => client.rpc<void>('whatsapp_ask_v1', params: {
          'p_kind': kind.targetWire,
          'p_conversation': contextId,
          'p_body': body,
          'p_request_id': requestId,
        }),
      );
}
