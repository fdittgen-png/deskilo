// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Somebody who is here already, as the server answers it to a form and at the lines of a file.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

import '../same_person.dart';

/// The hit in [json], read for [context]; null for a kind this app does not know yet.
PersonHit? personHitOf(Object? json, {required String context}) {
  final r = JsonReader.of(json, context: context);
  final kind = PersonHitKind.values.where((k) => k.wire == r.string('kind')).firstOrNull;
  if (kind == null) return null;
  final map = json! as Map<Object?, Object?>;
  final of = map['of'];
  return PersonHit(
    kind: kind,
    id: r.string('id'),
    name: r.stringOr('name'),
    relation: switch (map['relation']) {
      'works_for' => PersonHitRelation.worksFor,
      'contact_of' => PersonHitRelation.contactOf,
      _ => PersonHitRelation.same,
    },
    strength: switch (map['strength']) {
      'probably' => PersonHitStrength.probably,
      'could_be' => PersonHitStrength.couldBe,
      _ => PersonHitStrength.nameOnly,
    },
    reason: r.stringOr('reason'),
    since: r.dateTimeOrNull('since'),
    until: r.dateTimeOrNull('until'),
    archived: map['archived'] == true,
    invoices: map['invoices'] as int?,
    roles: {for (final role in (map['roles'] as List<Object?>?) ?? const []) '$role'},
    of: of is Map ? of['name'] as String? : null,
    ofId: of is Map ? of['id'] as String? : null,
  );
}
