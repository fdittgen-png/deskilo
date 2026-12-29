// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The group of an item in the form for goods: which one is chosen, what it and the group above it say, and of each field
// whether its value comes from there or is the item's own. The form registers its fields here; it never asks which group
// said what.
import '../domain/item_groups.dart';
import '../domain/stock_config.dart';
import '../domain/stock_variants.dart' show SupplierItemMapping;
import 'stock_item_form_setup.dart';

/// What the group field of the form needs.
class StockItemGroupSetup {
  const StockItemGroupSetup({required this.groups, this.effective, this.costs, this.mayPrices = false, this.move});

  /// The groups of the business.
  final StockFormRead<ItemGroup> groups;

  /// The settings of the stored item with where each comes from: one entry; null for a new item.
  final StockFormRead<ItemEffective>? effective;

  /// What suppliers sell the stored item for; null for a new item and for whoever may not see the finances.
  final StockFormRead<SupplierItemMapping>? costs;

  /// Whether the person may see and change what an item costs and sells for.
  final bool mayPrices;

  /// Reads what moving the stored item to a group would change; null for a new item, which changes nothing.
  final Future<GroupAssigned> Function(String? groupId)? move;

  /// Why the group is not known; null when it is.
  Object? get error => groups.error ?? effective?.error;

  /// Reads what is needed, or reads it again. The buying prices are read only where a group works out a price from them; that
  /// they could not be read is said at the price, not at the group.
  Future<void> read() async {
    await Future.wait([groups.read(), ?effective?.read()]);
    if (groups.value?.any((g) => g.params[ItemGroupParam.targetMargin.wire] != null) ?? false) await costs?.read();
  }
}

/// One field of the form that a group can fill. A [live] one is empty while the item follows its group, a copied one holds
/// the group's value itself; a [fixed] one can no longer change.
typedef _Followed = ({Object? Function() read, void Function(Object? value) put, bool Function() fixed, bool live, Object? base});

/// The group of one open form and what it gives.
class StockItemGroupDraft {
  StockItemGroupDraft(this.setup, {required this._made}) {
    _takeStored();
  }

  final StockItemGroupSetup setup;

  /// Whether the item is stored: only then is there a value of its own to take back.
  final bool Function() _made;

  /// The group chosen; null for none.
  String? groupId;

  final Map<String, _Followed> _fields = {};

  /// The value each field got here last: one that differs was typed by the person.
  final Map<String, Object?> _put = {};

  /// The settings the stored item keeps its own value of, although it may be the group's.
  final Set<String> _own = {};

  /// The group the last save found changed or deleted; null when it found none.
  String? moved;

  /// The settings the person gave back to the group.
  final Set<String> _given = {};

  /// What a refused save read of an item that somebody else changed; null while the form knows it as it was opened.
  ItemEffective? _changed;

  /// The settings in force of the stored item, as they were read last; null for a new item.
  ItemEffective? get _inForce => _changed ?? setup.effective?.value?.firstOrNull;

  /// The group the stored item is in.
  String? get storedGroup => _inForce?.groupId;

  /// The stored settings with where each comes from; none for a new item.
  Map<String, EffectiveParam> get _stored => _inForce?.params ?? const {};

  /// Starts from the group of the stored item and the values it keeps as its own.
  void _takeStored() {
    groupId = storedGroup;
    _takeOwn();
  }

  /// Remembers which values the stored item keeps as its own.
  void _takeOwn() {
    _own
      ..clear()
      ..addAll([if (storedGroup != null) for (final e in _stored.entries) if (e.value.own) e.key]);
  }

  /// Reads the groups again after they could not be read.
  Future<void> readAgain() async {
    await setup.read();
    if (setup.effective != null && setup.error == null) _changed = null;
    if (setup.error == null && groupId == null) _takeStored();
  }

  /// Makes a field of the form follow the group for [parameter].
  void follow(String parameter, {required Object? Function() read, required void Function(Object? value) put, bool Function()? fixed, bool live = false}) {
    final now = read();
    _fields[parameter] = (read: read, put: put, fixed: fixed ?? () => false, live: live, base: now);
    _put[parameter] = now;
  }

  /// The groups to choose from.
  List<ItemGroup> get groups => setup.groups.value ?? const []; // empty-ok: the form says itself that they were not read

  /// The chosen group and the one above it, in the order their values count.
  List<ItemGroup> get _chain {
    ItemGroup? of(String? id) => groups.where((g) => g.id == id).firstOrNull;
    final own = of(groupId);
    return [?own, ?of(own?.parentId)];
  }

  /// What the group says of [parameter] and which group it is, the nearer one first; null when neither does.
  ({Object value, String group})? given(String parameter) => itemGroupProposal(groups, groupId, parameter);

  /// Whether the item has a value of its own for [parameter], typed here or stored so.
  bool isOwn(String parameter) {
    final f = _fields[parameter];
    if (f == null) return _own.contains(parameter);
    if (f.live) return !_none(f.read());
    return _own.contains(parameter) || !_same(f.read(), _put[parameter]);
  }

  static bool _none(Object? value) => value == null || value == '';

  /// Whether two values are the same as a person reads them: a number may be typed text here and a number there.
  static bool _same(Object? a, Object? b) => _none(a) ? _none(b) : '$a' == '$b';

  /// Chooses the group [id]: every field that has no value of its own takes the group's, or its first one back.
  void choose(String? id) {
    final own = {for (final p in _fields.keys) if (isOwn(p)) p};
    groupId = id;
    for (final e in _fields.entries) {
      if (e.value.live || own.contains(e.key) || e.value.fixed()) continue;
      _fill(e.key, given(e.key)?.value ?? e.value.base);
    }
  }

  /// Puts [value] into the field of [parameter] and remembers what stands there now.
  void _fill(String parameter, Object? value) {
    final f = _fields[parameter]!;
    f.put(value);
    _put[parameter] = f.read();
  }

  /// Gives the field of [parameter] back to the group.
  void useGroup(String parameter) {
    final f = _fields[parameter]!;
    _own.remove(parameter);
    if (f.live) return f.put(null);
    if (_made()) _given.add(parameter);
    _fill(parameter, given(parameter)?.value ?? f.base);
  }

  /// Where the value in the field of [parameter] comes from; null where the group says nothing of it. [group] is null for
  /// the item's own value, and [back] says whether it can be given back.
  ({String? group, bool back})? source(String parameter) {
    final from = given(parameter), f = _fields[parameter];
    if (from == null || f == null) return null;
    final own = isOwn(parameter);
    final source = itemValueSource(from, f.live ? from.value : f.read(), own: own);
    return source == null ? null : (group: source.group, back: own && !f.fixed());
  }

  /// The settings a save gives back to the group: the server keeps a value as the item's own until it is told so.
  Set<String> get inherited => groupId == null ? const {} : {for (final p in _given) if (!isOwn(p)) p};

  /// What the group gives that this form has no field for: it counts for the item and is set in the group only.
  List<({String parameter, Object value})> get others => [
    for (final p in [...itemGroupEditable, ...itemGroupUnits, ...itemGroupProposals])
      if (!_fields.containsKey(p) && !_own.contains(p) && !(_priced.contains(ItemGroupParam.of(p)) && (!setup.mayPrices || saysPrice())))
        if (given(p) case final from? when !(saysReorder() && _reordered.contains(ItemGroupParam.of(p)))) (parameter: p, value: from.value),
  ];

  /// The values that say what an item is sold for: only for whoever may see that.
  static const _priced = {ItemGroupParam.priceRounding, ItemGroupParam.targetMargin};

  /// Somebody else changed the item while the form was open: [now] is in force. An item they moved out of the group
  /// [before] is shown in its new one, unless another group was chosen here. A field is then the item's own only where it
  /// holds something else than what is stored now.
  Future<void> takeOver(ItemEffective now, {required String? before}) async {
    final chosenHere = groupId != before;
    _changed = now;
    // the new group may have been made, or given other values, after the form was opened
    if (now.groupId != before) await setup.groups.read();
    _takeOwn();
    if (chosenHere) return;
    groupId = now.groupId;
    for (final e in _fields.entries.toList()) {
      final f = e.value, stored = now.params[e.key];
      if (f.live || stored == null) continue;
      _put[e.key] = stored.value;
      _fields[e.key] = (read: f.read, put: f.put, fixed: f.fixed, live: f.live, base: stored.value);
    }
  }

  /// The values that say when an item is ordered again.
  static const _reordered = {ItemGroupParam.reorderPointDefault, ItemGroupParam.reorderQuantityDefault};

  /// Whether the form has the fields of the reorder point.
  bool Function() saysReorder = () => false;

  /// Whether the form says itself what the margin and the rounding make of the price.
  bool Function() saysPrice = () => false;

  /// What the group [id] is called; null where it is not known.
  String? nameOf(String? id) => groups.where((g) => g.id == id).firstOrNull?.name;

  /// Reads the groups again before the chosen one is sent. When it is not the one the form showed, its values are taken in
  /// anew, what was typed stays, and the save is refused with its name in [moved].
  Future<void> verify() async {
    final before = _chain;
    if (before.isEmpty) return;
    await setup.groups.read();
    if (setup.groups.error case final error?) Error.throwWithStackTrace(error, StackTrace.current);
    final now = _chain;
    if (before.length == now.length && before.indexed.every((g) => now[g.$1].id == g.$2.id && now[g.$1].revision == g.$2.revision)) return;
    choose(now.isEmpty ? groups.where((g) => g.id == storedGroup).firstOrNull?.id : groupId);
    moved = before.first.name;
    throw const StockConfigStale();
  }
}
