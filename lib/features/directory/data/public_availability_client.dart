// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2833 slice 3 (ADR 0055) -- asks one host directory.availability.read, anonymously: a fresh client behind
// OriginOnlyClient with that installation's publishable key, never a person's session. A host that does not offer the
// read is unsupported, never unavailable. The answer is kept only as the contract's codec allows; its offers carry the
// host's own identity as their source. A host that cannot be reached throws: the searcher (slice 4) bounds and reports
// each host.
import 'package:http/http.dart' as http;
import 'package:meta/meta.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/backend/connected_installations.dart';
import '../../../core/codes/pg_code.dart';
import '../../../core/data/server_error.dart';
import '../../../core/public_network/data/public_network_client.dart';
import '../../../core/public_network/public_network_codec.dart';
import '../../../core/public_network/public_network_negotiator.dart';
import '../../../core/public_network/public_network_operations.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/availability_answer.dart';
import '../domain/offer_comparison.dart';
import '../domain/public_workspace.dart';

class PublicAvailabilityClient {
  PublicAvailabilityClient({
    http.Client Function()? transport,
    PublicNetworkNegotiator? negotiator,
  }) : transport = transport ?? http.Client.new,
       negotiator = negotiator ?? PublicNetworkNegotiator(transport: transport);

  final http.Client Function() transport;
  final PublicNetworkNegotiator negotiator;

  static const _read = PublicNetworkOperations.directoryAvailabilityRead;

  /// Asks the installation at [origin] (publishable [key]) [question].
  Future<AvailabilityAnswer> read(
    String origin,
    String key,
    AvailabilityQuestion question,
  ) async {
    try {
      await negotiator.negotiate(origin, key, _read);
    } on PublicActionRefusal catch (r, st) {
      if (r.reason == PublicRefusalReason.unreachable) rethrow;
      TraceLogger.instance.log(
        TraceLevel.info,
        'public_availability',
        '$origin does not offer the read: ${r.reason.name}',
        stackTrace: st,
      );
      return const AvailabilityAnswer.notOffered();
    }
    final client = SupabaseClient(
      origin,
      key,
      httpClient: OriginOnlyClient(origin, transport()),
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    try {
      final raw = await client
          .rpc<Object?>(
            _read.rpc!,
            params: {
              'p_workspace': question.workspaceId,
              'p_from': question.from.toUtc().toIso8601String(),
              'p_to': question.to.toUtc().toIso8601String(),
              'p_resource': question.resource,
              'p_party_size': question.partySize,
            },
          )
          .timeout(Duration(seconds: _read.timeoutSeconds ?? 12));
      return readAvailabilityAnswer(raw, source: origin);
    } on Object catch (e, st) {
      // A descriptor that listed the read on a server without it: still not offered, never unavailable.
      if (serverErrorCode(e) != PgCode.pgrstFunctionNotFound) rethrow;
      negotiator.forget(origin);
      TraceLogger.instance.log(
        TraceLevel.info,
        'public_availability',
        '$origin has no availability read',
        stackTrace: st,
      );
      return const AvailabilityAnswer.notOffered();
    } finally {
      await client.dispose();
    }
  }
}

/// Reads a host's answer under the contract; throws [PublicContractRefusal] when it cannot be honoured (no status,
/// a status this version does not know, or a term it must understand and does not). Pure.
@visibleForTesting
AvailabilityAnswer readAvailabilityAnswer(
  Object? raw, {
  required String source,
}) {
  final a = decodePublicRecord(_answerSchema, raw);
  final status = AvailabilityStatus.fromWire(a['status']);
  if (status == null) {
    throw const PublicContractRefusal(
      _answerSchema,
      'status',
      'unknown status',
    );
  }
  final retry = a['retry_after'] as int?;
  return AvailabilityAnswer(
    status: status,
    checkedAt: DateTime.parse(a['checked_at']! as String),
    expiresAt: DateTime.parse(a['expires_at']! as String),
    timeZone: a['time_zone']! as String,
    retryAfter: retry == null ? null : Duration(seconds: retry),
    notChecked: a['not_checked'] as List<String>? ?? const [],
    offers: status != AvailabilityStatus.available
        ? const []
        : [
            for (final o in a['offers'] as List? ?? const [])
              ?_offerOf(o as Map<String, Object?>, source),
          ],
  );
}

const _answerSchema = 'AvailabilityAnswer';

Offer? _offerOf(Map<String, Object?> o, String source) {
  final tax = PublicTaxTreatment.values
      .where((t) => t.name == o['tax_treatment'])
      .firstOrNull;
  final certainty = OfferCertainty.values
      .where((c) => c.name == o['certainty'])
      .firstOrNull;
  if (tax == null || certainty == null) return null;
  final unit = OfferUnit.values.where((u) => u.name == o['unit']).firstOrNull;
  final validUntil = o['valid_until'] as String?;
  return Offer(
    source: source,
    terms: OfferTerms(
      currency: o['currency']! as String,
      priceMinor: o['amount_minor']! as int,
      taxTreatment: tax,
      certainty: certainty,
      unit: unit,
      coveredMinutes: unit == OfferUnit.session
          ? o['duration_minutes'] as int?
          : null,
      resource: o['resource'] as String?,
      partySize: o['party_size'] as int?,
      eligibility: o['eligibility'] as String?,
      mandatoryFeesMinor: o['fees_minor'] as int?,
      validUntil: validUntil == null ? null : DateTime.parse(validUntil),
    ),
  );
}
