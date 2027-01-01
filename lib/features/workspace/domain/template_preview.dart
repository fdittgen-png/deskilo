// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1280 S2 — what applying a template to THIS workspace would change, as
// the server computed it (`preview_workspace_template`, 0230).
//
// The client never compares configurations itself: the server's
// change-set is the one the apply will perform, so a preview drawn from
// anything else could promise a change that does not happen.
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:meta/meta.dart';

import 'configuration_refusal.dart';
import 'configuration_rows.dart';
import 'template_contents.dart';
import 'workspace_feature.dart';

/// The groups a template is applied by — the only vocabulary the UI shows
/// (#1276 decision 2). Wire names are `deployable_entities().group`;
/// `template_groups_test` pins the set against the migration.
enum TemplateGroup {
  space('space'),
  hoursBooking('hours_booking'),
  pricingCredits('pricing_credits'),
  calendarNavigation('calendar_navigation'),
  wording('wording'),
  rolesAccess('roles_access'),
  forms('forms'),
  appearance('appearance'),
  documentsOperations('documents_operations'),

  /// A group a newer server names: shown, never selectable.
  unknown('');

  const TemplateGroup(this.wire);
  final String wire;

  static TemplateGroup fromWire(String? raw) => TemplateGroup.values
      .firstWhere((g) => g.wire == raw && g != unknown, orElse: () => unknown);

  /// Groups whose application moves money or who may do what: applying
  /// one asks for a confirmation that names it.
  bool get needsConfirmation => this == pricingCredits || this == rolesAccess;
}

enum TemplateCompatibility {
  supported,
  partial,
  notSupported,
  unknown;

  static TemplateCompatibility fromWire(String? raw) => switch (raw) {
        'supported' => supported,
        'partial' => partial,
        'not_supported' => notSupported,
        _ => unknown,
      };
}

enum TemplateGroupState {
  /// Nothing like it here yet: selected by default.
  isNew,

  /// Would change what this workspace has: unselected by default, so the
  /// existing configuration is kept unless somebody chooses otherwise.
  change,

  /// Already the same: nothing to apply.
  matching,

  /// The server says it needs a person's attention first; not selectable.
  needsAttention,

  unknown;

  static TemplateGroupState fromWire(String? raw) => switch (raw) {
        'new' => isNew,
        'change' => change,
        'matching' => matching,
        'needs_attention' => needsAttention,
        _ => unknown,
      };
}

/// Why a row of a configuration asks for a look before it is applied.
enum TemplateRowReason {
  /// This business has its own row of this name, and it stays.
  clash('clash'),

  /// Some fields were changed here and in the configuration; those stay.
  changedHere('changed_here'),

  /// This business said it itself, and keeps it.
  keptHere('kept_here'),

  /// Numbers were issued here with more of the date than the configuration has: one could come twice.
  numberDate('number_date'),

  /// The series would start again more often than it shows its date: a number could come twice.
  numberPair('number_pair'),

  /// It is priced in another currency, so it stays out.
  currency('currency'),

  /// What it refers to is not here and does not come along, so it stays out.
  unlinked('unlinked'),

  /// A reason a newer server gives, or one that is about more than the row.
  unknown('');

  const TemplateRowReason(this.wire);

  /// The reason the server sends.
  final String wire;

  /// Whether the row does not arrive at all.
  bool get staysOut => this == currency || this == unlinked;

  /// Whether it only says that what stands here stays, or that the row stays out; the rest of the group can be applied then. For any other reason
  /// the group as a whole would be refused, or nobody knows.
  bool get stays => switch (this) {
    clash || changedHere || keptHere || currency || unlinked => true,
    numberDate || numberPair || unknown => false,
  };

  /// [raw] as this app reads it; one it does not know is [unknown].
  static TemplateRowReason fromWire(String? raw) =>
      values.firstWhere((r) => r != unknown && r.wire == raw, orElse: () => unknown);
}

/// One row that does not simply arrive: its part and name, why, and for a change made here the fields that stay.
typedef TemplateRowNote = ({String entity, String name, TemplateRowReason reason, List<String> fields});

/// One group of a configuration as the server compared it with this business.
class TemplateGroupPreview {
  const TemplateGroupPreview({
    required this.group,
    required this.wire,
    required this.state,
    required this.itemCount,
    this.reason,
    this.customized = false,
    this.comesAgain = const [],
    this.featureChanges = const {},
    this.notes = const [],
    this.arrives = const TemplateContents(),
  });

  final TemplateGroup group;

  /// The server's name for the group, kept for the apply request even when
  /// this build does not know it.
  final String wire;
  final TemplateGroupState state;

  /// How many rows and settings applying the group changes; a row that stays as it is here does not count.
  final int itemCount;

  /// The classes, services, articles and passes the group adds; a row that stands here already does not count.
  final TemplateContents arrives;

  /// The rows that stay as they are here, wholly or in part, and those that stay out.
  final List<TemplateRowNote> notes;

  /// The server's reason code for [TemplateGroupState.needsAttention].
  final String? reason;

  /// #1280 S4 — this workspace changed something here since it last
  /// applied the same template. Offered, never ticked by default.
  final bool customized;

  /// The names of what an earlier version brought and this business renamed or removed: taken in, it arrives again.
  final List<String> comesAgain;

  /// #1330 — the feature flags this group would flip, `dbKey -> on`, read
  /// from the server's `feature_flags` item: the map before, resolved
  /// against the registry the way the app reads any stored map (an absent
  /// key is its default), against the map after. Only what differs.
  final Map<String, bool> featureChanges;

  /// Whether all that needs a look is rows that stay as they are here: applying the rest harms none of them.
  bool get _onlyStays => notes.isNotEmpty && notes.every((n) => n.reason.stays);

  /// Offered for selection at all.
  bool get selectable =>
      group != TemplateGroup.unknown &&
      (state == TemplateGroupState.isNew ||
          state == TemplateGroupState.change ||
          state == TemplateGroupState.needsAttention && _onlyStays && itemCount > 0);

  /// Whether a person should look at it before the others.
  bool get needsLook => state == TemplateGroupState.needsAttention || notes.isNotEmpty;

  /// Ticked when the sheet opens.
  bool get selectedByDefault =>
      state == TemplateGroupState.isNew && selectable && !customized;
}

class TemplatePreview {
  const TemplatePreview({
    required this.compatibility,
    required this.groups,
    this.reason,
    this.refused = const [],
  });

  /// What would stay out of this business, and why.
  final List<ConfigurationRefusal> refused;

  final TemplateCompatibility compatibility;
  final String? reason;
  final List<TemplateGroupPreview> groups;

  /// The groups as they are read: what needs a look first, each half in the server's order.
  List<TemplateGroupPreview> get lookFirst => [
    ...groups.where((g) => g.needsLook),
    ...groups.where((g) => !g.needsLook),
  ];

  /// Every feature flip the whole template would make, across groups.
  Map<String, bool> get featureChanges => {
        for (final g in groups) ...g.featureChanges,
      };

  bool get applicable =>
      compatibility == TemplateCompatibility.supported ||
      compatibility == TemplateCompatibility.partial;

  /// What stays out when [selected] is applied: a part that could be ticked and is not brings nothing, so nothing of it is
  /// left out.
  List<ConfigurationRefusal> leftOutOf(Set<String> selected) {
    final declined = {for (final g in groups) if (g.selectable && !selected.contains(g.wire)) g.wire};
    return [for (final r in refused) if (!declined.contains(r.group)) r];
  }

  /// The number of changes applying [selected] performs — the count the
  /// button names.
  int changesFor(Set<String> selected) => [
        for (final g in groups)
          if (selected.contains(g.wire)) g.itemCount,
      ].fold(0, (a, b) => a + b);

  factory TemplatePreview.fromJson(Map<String, dynamic> json) {
    final r = JsonReader(json, context: 'template_preview');
    final groups = <TemplateGroupPreview>[
      for (final raw in r.list('groups'))
        if (raw is Map) _groupPreview(JsonReader.of(raw, context: r.context)),
    ];
    return TemplatePreview(
      compatibility:
          TemplateCompatibility.fromWire(r.stringOrNull('compatibility')),
      reason: r.stringOrNull('reason'),
      groups: groups,
      refused: ConfigurationRefusal.listFrom(json),
    );
  }

  static TemplateGroupPreview _groupPreview(JsonReader g) {
    final items = g.json['items'];
    return TemplateGroupPreview(
      group: TemplateGroup.fromWire(g.stringOrNull('group')),
      wire: g.stringOr('group'),
      state: TemplateGroupState.fromWire(g.stringOrNull('state')),
      itemCount: g.list('items').where((i) => !_staysWhole(i)).length,
      notes: [for (final i in g.list('items')) ?_noteOf(i)],
      arrives: _arriving(g.list('items')),
      reason: g.stringOrNull('reason'),
      customized: g.boolOr('customized', fallback: false),
      comesAgain: _comingAgain(g.list('items')),
      featureChanges: featureChangesOf(items is List ? items : null),
    );
  }
}

/// The names of the [items] that would be added although an earlier version brought them. Of a floor plan only the outermost
/// place is named: a room comes with its desks and seats.
List<String> _comingAgain(List<Object?> items) {
  final added = [
    for (final i in items)
      if (i is Map)
        if (JsonReader.of(i, context: 'template_preview') case final row
            when row.stringOr('op') == 'add' && row.boolOr('customized', fallback: false))
          (plan: row.stringOr('entity') == 'floor_plan', key: row.stringOr('key')),
  ];
  // a place is keyed 'D:Floor/Room/Desk': one letter for its kind, then the way to it
  final places = {for (final a in added) if (a.plan && a.key.length > 2) a.key.substring(2)};
  bool inside(String way) => way.contains('/') && places.contains(way.substring(0, way.lastIndexOf('/')));
  return [
    for (final a in added)
      if (!a.plan) a.key,
    for (final way in places)
      if (!inside(way)) way.split('/').last,
  ];
}

/// What stands here and what would stand here after the apply, as [item] of the change set says it.
({Object? before, Object? after}) _sides(Map<Object?, Object?> item) => (before: item['before'], after: item['after']);

/// What the [items] of a group add that a business offers, counted by the same rule as a stored configuration. The packages
/// of an article travel with the services and have no name of their own.
TemplateContents _arriving(List<Object?> items) {
  List<Object?> added(String entity) => [
    for (final item in items)
      if (item is Map && _noteOf(item) == null && JsonReader.orEmpty(item).stringOr('entity') == entity)
        if (_sides(item) case (before: null, after: final Map<Object?, Object?> row) when row.containsKey('name')) row,
  ];
  return TemplateContents.of({
    'tables': {
      ConfigurationTable.services.wire: added('services'),
      ConfigurationTable.passes.wire: added('passes'),
    },
  });
}

/// What [item] says about a row that asks for a look; null for one that simply arrives.
TemplateRowNote? _noteOf(Object? item) {
  if (item is! Map) return null;
  final r = JsonReader.of(item, context: 'template_preview_item');
  if (!r.boolOr('attention', fallback: false)) return null;
  return (
    entity: r.stringOr('entity'),
    name: r.stringOr('key'),
    reason: TemplateRowReason.fromWire(r.stringOrNull('reason')),
    fields: [for (final f in r.list('fields')) '$f'],
  );
}

/// Whether [item] only says that a row stays or stays out: nothing changes here because of it.
bool _staysWhole(Object? item) {
  final note = _noteOf(item);
  if (item is! Map || note == null || !note.reason.stays) return false;
  if (note.reason.staysOut) return true;
  final (:before, :after) = _sides(item);
  return jsonEncode(before) == jsonEncode(after);
}

/// The flips a group's items announce for `feature_flags`, or nothing.
///
/// A `workspace` item carries the whole map before and after; the delta
/// is computed here, once, from the server's own two maps — never from a
/// copy of the row the client holds (#1329 decision 2).
@visibleForTesting
Map<String, bool> featureChangesOf(List<dynamic>? items) {
  final out = <String, bool>{};
  for (final item in items ?? const <Object?>[]) {
    if (item is! Map || item['key'] != 'feature_flags') continue;
    final sides = _sides(item);
    final before = resolveEnabledFeatures(_flagMap(sides.before));
    final after = resolveEnabledFeatures(_flagMap(sides.after));
    for (final f in WorkspaceFeature.values) {
      final was = before.contains(f);
      final will = after.contains(f);
      if (was != will) out[f.dbKey] = will;
    }
  }
  return out;
}

Map<String, dynamic> _flagMap(Object? raw) =>
    raw is Map ? Map<String, dynamic>.from(raw) : const <String, dynamic>{};
