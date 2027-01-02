// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What needs you is made of sources. Each feature that owns a kind of work
// gives one: its own read, behind its own feature and permission. The
// workspace names the seam and composes the answers; lib/app hands the
// sources in (attention_wiring.dart), as it does the Overview's Today cards,
// so the workspace imports none of the features that own the data.
import 'package:flutter/widgets.dart' show BuildContext;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderOrFamily;

import '../../../core/codes/dk_code.dart';
import '../../../core/data/read_to_end.dart';
import '../../../core/data/server_error.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/attention.dart';
import '../domain/workspace_feature.dart';
import '../domain/workspace_permission.dart';

/// One kind of work a feature can say is waiting, and how to read it.
///
/// Registered by lib/app in [attentionSourcesProvider]; read by
/// `attentionProvider`, which asks [opensFor] before it calls [lines], so a
/// person without the feature or the permission never costs the read.
class AttentionSource {
  const AttentionSource({
    required this.id,
    required this.lines,
    this.feature,
    this.permissions = const {},
    this.reads = const [],
  });

  /// The source's name: the part a failed read names, and the first part of
  /// the id of every line it gives.
  final String id;

  /// The feature the work belongs to; null when it is every business's.
  final WorkspaceFeature? feature;

  /// Every permission the person needs, both to see the line and to open
  /// the screen it leads to.
  final Set<WorkspacePermission> permissions;

  /// The providers the source reads, invalidated when the person asks to
  /// read a failed part again.
  final List<ProviderOrFamily> reads;

  /// The lines waiting now: none when nothing waits. Called only once
  /// [opensFor] said yes; a throw is that part not read, never "nothing".
  final Future<List<Attention>> Function(Ref ref) lines;

  /// Whether a person with [features] and [held] may be shown this work: its
  /// feature on and every permission it needs held.
  bool opensFor(
    Set<WorkspaceFeature> features,
    Set<WorkspacePermission> held,
  ) =>
      (feature == null || features.contains(feature)) &&
      permissions.every(held.contains);
}

/// The sources of What needs you, in the order their lines win a double
/// (the first source to name a thing keeps it when two lines are equally
/// precise). None until the app gives them.
final attentionSourcesProvider = Provider<List<AttentionSource>>(
  (ref) => const [],
);

/// What the line of a waiting decision asks, in words; null when it is no decision, or its request does not say enough
/// for a question.
typedef AttentionQuestion = String? Function(BuildContext context, WidgetRef ref, Attention item);

/// The questions of the decisions, which the app gives as it gives the sources. Without them a line says the kind of its
/// decision.
final attentionQuestionProvider = Provider<AttentionQuestion>((ref) => (_, _, _) => null);

/// The lines of [source] for a person with [features] and [held]: none when
/// the source is closed to them (its read is not called), its lines stamped
/// with its id, or one row naming it when the read failed, so the other
/// sources still show and the list never reads as empty. The failure is
/// traced, since the row itself only says which part.
Future<List<Attention>> readAttentionSource(
  Ref ref,
  AttentionSource source,
  Set<WorkspaceFeature> features,
  Set<WorkspacePermission> held,
) async {
  if (!source.opensFor(features, held)) return const [];
  try {
    return [
      // held to its end: a source left halfway would be told as one that could not be read
      for (final line in await readToEnd(ref, () => source.lines(ref))) _stamped(line, source.id),
    ];
  } on Object catch (e, st) {
    // a part that is not shown to a visitor of a made-up business is no work of theirs, and no failure
    if (serverErrorCode(e) == DkCode.dkr38) return const [];
    TraceLogger.instance.warn(
      'workspace',
      'attention: ${source.id} unread',
      error: e,
      stackTrace: st,
    );
    return [Attention.unread(source.id)];
  }
}

/// [line] carrying [sourceId], so its id says where it comes from; a line
/// that names its source already keeps it.
Attention _stamped(Attention line, String sourceId) => line.source.isNotEmpty
    ? line
    : Attention(
        kind: line.kind,
        subject: line.subject,
        action: line.action,
        waitingSince: line.waitingSince,
        count: line.count,
        route: line.route,
        about: line.about,
        source: sourceId,
        record: line.record,
        dueOn: line.dueOn,
        waits: line.waits,
        owed: line.owed,
        document: line.document,
        leaver: line.leaver,
        business: line.business,
        address: line.address,
        number: line.number,
        done: line.done,
      );
