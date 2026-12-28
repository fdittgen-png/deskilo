// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the form of a WhatsApp group holds, what a save of it changes, and what is wrong with it before anything is sent.
import '../../../core/failure/saved_as_seen.dart';
import '../../../core/links/whatsapp_group_rules.dart';
import 'whatsapp_group.dart';
import 'whatsapp_group_refusal.dart';

/// The columns of a group, as the server names them.
abstract final class WhatsappGroupColumn {
  static const name = 'name', purpose = 'purpose', link = 'link', audience = 'audience', inUse = 'in_use';
}

/// The values of one group as the form holds them.
class WhatsappGroupDraft {
  const WhatsappGroupDraft({required this.name, required this.purpose, required this.link, required this.audience, required this.inUse});

  /// The values [group] has.
  WhatsappGroupDraft.of(ManagedWhatsappGroup group)
    : this(name: group.name, purpose: group.purpose, link: group.link, audience: group.audience, inUse: group.inUse);

  final String name, purpose, link;

  /// Null while a kind is chosen and nothing of it.
  final WhatsappAudience? audience;
  final bool inUse;

  /// By column, the values as a save sends them.
  Map<String, Object?> toColumns() => {
    WhatsappGroupColumn.name: name.trim(),
    WhatsappGroupColumn.purpose: purpose.trim(),
    WhatsappGroupColumn.link: link.trim(),
    WhatsappGroupColumn.audience: audience?.toJson(),
    WhatsappGroupColumn.inUse: inUse,
  };

  /// What this makes different of [seen]; a new group (null) sends everything and has seen nothing.
  SeenChanges changesSince(Map<String, Object?>? seen) {
    final now = toColumns();
    if (seen == null) return SeenChanges(seen: const {}, changed: now);
    final differ = [for (final column in now.keys) if (whatsappColumnText(column, now[column]) != whatsappColumnText(column, seen[column])) column];
    return SeenChanges(seen: {for (final c in differ) c: seen[c]}, changed: {for (final c in differ) c: now[c]});
  }

  /// The longest name and purpose the server takes.
  static const nameLimit = 80, purposeLimit = 300;

  /// What has to be put right first. A link that stands already ([keptLink]) is not judged again, as on the server.
  Set<WhatsappGroupProblem> problems({String? keptLink}) => {
    if (name.trim().isEmpty || name.trim().length > nameLimit) WhatsappGroupProblem.name,
    if (purpose.trim().length > purposeLimit) WhatsappGroupProblem.purpose,
    if (link.trim() != keptLink && (link.trim().isEmpty || !WhatsappGroupRules.isValid(link.trim()))) WhatsappGroupProblem.link,
    if (audience == null) WhatsappGroupProblem.audience,
  };
}

/// [value] of [column] in the form in which two of them are the same.
String whatsappColumnText(String column, Object? value) => switch (value) {
  {'kind': final Object? kind, 'roles': final List<Object?> roles} => '$kind:${([for (final role in roles) '$role']..sort()).join(',')}',
  final Map<String, Object?> audience => switch (whatsappAudienceOf(audience)) {
    WhatsappAudience(:final kind, :final id) => '${kind.name}:${id ?? ''}',
  },
  _ => '${value ?? ''}'.trim(),
};
