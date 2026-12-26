// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/backend/schema_version.dart' show isMissingFunction;
import '../../../core/trace/trace_logger.dart';
import '../domain/feature_choice.dart';
import '../domain/workspace_feature.dart';
import '../domain/workspace_feature_keys.dart';

/// Asks the server who chose each switch (feature_choices_v1).
class SupabaseFeatureChoices implements FeatureChoicesReader {
  /// Reads with [_client], as the person who is signed in.
  const SupabaseFeatureChoices(this._client);

  final SupabaseClient _client;

  @override
  Future<Map<WorkspaceFeature, FeatureChoice>> choices(String workspaceId) async {
    try {
      final json = await _client.rpc<Object?>('feature_choices_v1', params: {'p_workspace': workspaceId});
      return _featureChoicesOf(json);
    } on Object catch (e, st) {
      if (e is! PostgrestException || !isMissingFunction(e)) rethrow;
      // a server of before keeps no such record: nothing is known of any switch
      TraceLogger.instance.log(TraceLevel.debug, 'workspace', 'feature_choices_v1: not on this server', error: e, stackTrace: st);
      return const {};
    }
  }
}

/// The choices in an answer of feature_choices_v1.
Map<WorkspaceFeature, FeatureChoice> _featureChoicesOf(Object? json) {
  final choices = <WorkspaceFeature, FeatureChoice>{};
  for (final row in JsonReader.of(json, context: 'feature choices').list('choices')) {
    final reader = JsonReader.of(row, context: 'feature choice');
    final feature = workspaceFeatureOfKey(reader.string('key'));
    final source = FeatureChoiceSource.fromWire(reader.string('source'));
    // a function or a source of a newer server
    if (feature == null || source == null) continue;
    choices[feature] = FeatureChoice(
      on: reader.isTrue('on'),
      at: reader.dateTime('at'),
      source: source,
      place: FeatureChoicePlace.fromWire(reader.stringOrNull('place')),
      kind: reader.stringOrNull('kind'),
      name: reader.stringOrNull('name'),
      version: reader.raw('version')?.toString(),
      by: reader.stringOrNull('by'),
    );
  }
  return choices;
}
