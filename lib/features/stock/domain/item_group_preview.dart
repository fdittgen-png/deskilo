// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a changed group, or the move of an item into another group, does to the items: one line per item and setting, as the
// server answers it before anything is saved. The server names at most two hundred lines; the counts stay complete.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

/// What happens to one setting of one item.
enum ItemGroupEffect {
  /// The item takes the new value.
  changes('changes'),

  /// The item has a value of its own and keeps it.
  keepsOwn('keeps_own'),

  /// The new value cannot reach the item.
  cannot('cannot');

  const ItemGroupEffect(this.wire);
  final String wire;

  /// The effect the server names [wire]; null for one this version does not know.
  static ItemGroupEffect? of(String? wire) => values.where((e) => e.wire == wire).firstOrNull;
}

/// One line of a preview: an item, a setting and what happens to it.
class GroupPreviewRow {
  const GroupPreviewRow({required this.itemId, required this.item, required this.parameter, required this.effect, this.oldValue, this.newValue, this.reason, this.hidden = false});

  final String itemId;

  /// The item's name; null where an older server sent only the id.
  final String? item;
  final String parameter;
  final ItemGroupEffect effect;

  /// The value in force now: of an item that keeps its own, that one. An id arrives as a map with the `name` it stands for.
  final Object? oldValue;

  /// The value the group gives.
  final Object? newValue;

  /// Why the item cannot change; null for the other effects.
  final String? reason;

  /// Whether the values were kept back because the person may not see the finances.
  final bool hidden;
}

/// The lines of the answer [json], in the server's order. A server from before the lines names those it could not reach.
List<GroupPreviewRow> groupPreviewRows(Object? json) {
  final answer = json! as Map;
  final rows = answer['rows'] as List?;
  return [
    for (final raw in rows ?? answer['skipped'] as List? ?? const [])
      if (JsonReader.of(raw, context: 'item_group_preview') case final r)
        if (rows == null ? ItemGroupEffect.cannot : ItemGroupEffect.of(r.stringOrNull('what')) case final effect?)
          GroupPreviewRow(
            itemId: r.stringOr('item_id'),
            item: r.stringOrNull('item'),
            parameter: r.string('parameter'),
            effect: effect,
            oldValue: (raw as Map)['old'],
            newValue: raw['new'],
            reason: r.stringOrNull('reason'),
            hidden: r.boolOr('hidden', fallback: false),
          ),
  ];
}
