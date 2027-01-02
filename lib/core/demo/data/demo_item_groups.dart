// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4361 (G12) -- the Demo's item groups, in memory behind the same port as the server's, with the server's rules:
// a group holds parameters, an item inherits each one unless it keeps its own, a change shows (preview) what it
// reaches, what keeps its own value and what it cannot reach, and a group in use is not deleted. The shop's drinks
// group (shelf life 180 days, counted every 14 days) holds the milk and the syrup (which keeps its own shelf life)
// and a sub-group for hot drinks holds the beans; the mugs are in a group of homeware. The same request id answers
// once, as the server's does.
import '../../../features/stock/domain/stock_config_commands.dart';
import '../../ids/request_id.dart';
import '../../text/collation.dart';
import '../seed/demo_money_seed.dart';
import 'demo_stock_config_commands.dart';
import 'demo_stock_domain.dart';

class _Group {
  _Group(this.id, this.parentId, this.name, this.params);

  final String id;
  String? parentId;
  String name;
  int revision = 1;
  final Map<String, Object?> params;

  void setParams(Map<String, Object?> next) => params
    ..clear()
    ..addAll(next);
}

class DemoItemGroups implements ItemGroups {
  DemoItemGroups(this._workspaceId, this._config, this._now, {this._namesOf}) {
    if (_config case final DemoStockConfigCommands config) config.onSettingsChanged = _keepOwn;
    _groups['demo-group-drinks'] = _Group('demo-group-drinks', null, 'Drinks', {'tracking': 'lot', 'shelf_life_days': 180, 'count_every_days': 14, 'vat_rate_id': 'demo-vat-20', 'supply_class': 'general', 'price_rounding': '0.05', 'target_margin_bps': 3500, 'reorder_point_default': 12, 'reorder_quantity_default': 24, 'label_template': 'tag_58'});
    _groups['demo-group-hot'] = _Group('demo-group-hot', 'demo-group-drinks', 'Hot drinks', {'shelf_life_days': 365, 'price_rounding': '0.99', 'target_margin_bps': 4200});
    _groups['demo-group-home'] = _Group('demo-group-home', null, 'Homeware', {'tracking': 'none'});
    _member.addAll({'demo-item-milk': 'demo-group-drinks', 'demo-item-syrup': 'demo-group-drinks', 'demo-item-beans': 'demo-group-hot', 'demo-item-mugs': 'demo-group-home'});
    _own['demo-item-syrup'] = {'shelf_life_days': 365};
    // #4362 -- the gift basket carries a tag per piece, the crate of apples one tag per crate.
    // the mugs carry a tag per batch (the Demo binds a chip to them)
    // #4523 -- the drinks print price tags on the till's roll; the mugs a shelf label of their own
    _own['demo-item-mugs'] = {'tag_mode': 'per_batch', 'label_template': 'shelf_a4_2x7'};
    _own['demo-item-basket'] = {'tracking': 'serial', 'tag_mode': 'per_unit'};
    _own['demo-item-apples'] = {'tracking': 'lot', 'tag_mode': 'per_batch'};
  }

  final String _workspaceId;
  final StockConfigCommands _config;
  final DateTime Function() _now;

  /// The names of the items by id, for a preview.
  final Future<Map<String, String>> Function()? _namesOf;

  final Map<String, _Group> _groups = {};
  final Map<String, String> _member = {};
  final Map<String, Map<String, Object?>> _own = {};
  final List<GroupHistoryRow> _history = [];
  final Map<String, Object> _answers = {};

  static const _params = [...itemGroupEditable, ...itemGroupUnits];

  List<_Group> _childrenOf(String id) => [for (final g in _groups.values) if (g.parentId == id) g];

  /// The items of [group] and of its sub-groups.
  List<String> _itemsOf(String group) {
    final ids = {group, ..._childrenOf(group).map((g) => g.id)};
    return [for (final e in _member.entries) if (ids.contains(e.value)) e.key];
  }

  ({Object? value, String source, String? group}) _pick(String item, String param) {
    final own = _own[item];
    if (own != null && own.containsKey(param)) return (value: own[param], source: 'item', group: null);
    return _fromGroup(item, param) ?? (value: null, source: 'none', group: null);
  }

  /// What the group of [item], or the one above it, says of [param]; null when neither does.
  ({Object? value, String source, String? group})? _fromGroup(String item, String param) {
    final gid = _member[item];
    final g = gid == null ? null : _groups[gid];
    final parent = g?.parentId == null ? null : _groups[g!.parentId];
    final inGroup = g?.params[param];
    if (inGroup != null) return (value: inGroup, source: parent == null ? 'group' : 'subgroup', group: g!.name);
    final inParent = parent?.params[param];
    if (inParent != null) return (value: inParent, source: 'group', group: parent!.name);
    return null;
  }

  /// What the group [id] says, with what the group above it says where it is silent; null for a group nobody knows.
  Map<String, Object?>? valuesOf(String id) {
    final group = _groups[id];
    if (group == null) return null;
    return {
      for (final g in [?_groups[group.parentId], group])
        for (final e in g.params.entries)
          if (e.value != null) e.key: e.value,
    };
  }

  /// The order the server lists the groups in: by name, each sub-group under the group it belongs to.
  int _byName(_Group a, _Group b) {
    final top = compareNames(_groups[a.parentId]?.name ?? a.name, _groups[b.parentId]?.name ?? b.name);
    if (top != 0) return top;
    if ((a.parentId == null) != (b.parentId == null)) return a.parentId == null ? -1 : 1;
    return compareNames(a.name, b.name);
  }

  @override
  Future<List<ItemGroup>> groups(String workspaceId) async => workspaceId != _workspaceId
      ? const []
      : [
          for (final g in _groups.values.toList()..sort(_byName))
            ItemGroup(id: g.id, parentId: g.parentId, name: g.name, revision: g.revision, params: Map.of(g.params), items: _member.values.where((v) => v == g.id).length),
        ];

  @override
  Future<GroupSaved> save(String workspaceId, {required String requestId, required String groupId, required int expectedRevision, required ItemGroupDraft body, bool apply = true}) async {
    final replay = apply ? _answers[requestId] : null;
    if (replay is GroupSaved) return replay;
    final old = _groups[groupId];
    final change = _checked(groupId, expectedRevision, body.toJson(), old);
    final reached = old == null ? const <String>[] : _itemsOf(groupId);
    final effect = await _effectOf(old, change.parentId, change.changes, change.next, reached);
    final skipped = [
      for (final r in effect.rows)
        if (r.effect == ItemGroupEffect.cannot)
          SkippedItem(itemId: r.itemId, parameter: r.parameter, reason: r.reason!),
    ];
    final revision = (old?.revision ?? 0) + 1;
    final result = GroupSaved(groupId: groupId, revision: revision, created: old == null, applied: apply, items: reached.length, impact: effect.impact, skipped: skipped, rows: apply ? const [] : effect.rows);
    if (!apply) return result;
    (old ?? (_groups[groupId] = _Group(groupId, change.parentId, change.name, {})))
      ..name = change.name
      ..parentId = change.parentId
      ..revision = revision
      ..setParams(change.next);
    for (final e in effect.impact.entries) {
      _history.insert(0, GroupHistoryRow(at: _now(), groupId: groupId, parameter: e.key, oldValue: old?.params[e.key], newValue: change.changes[e.key], affected: e.value.affected, keptOwn: e.value.keptOwn, skipped: e.value.skipped));
    }
    return _answers[requestId] = result;
  }

  /// The save's content, refused as the server refuses it: a stale revision, no name, a name in use, a group
  /// that does not exist or nests too deep, per-piece tags without tracking by piece.
  ({String name, String? parentId, Map<String, Object?> changes, Map<String, Object?> next}) _checked(String groupId, int expectedRevision, Map<String, Object?> body, _Group? old) {
    if (old == null && expectedRevision != 0) throw const StockConfigRefused('group_id', StockRefusal.groupUnknown);
    if (old != null && old.revision != expectedRevision) throw const StockConfigStale();
    final name = (body['name'] as String?)?.trim() ?? old?.name;
    if (name == null || name.isEmpty) throw const StockConfigRefused('name', StockRefusal.required);
    final parentId = body.containsKey('parent_id') ? body['parent_id'] as String? : old?.parentId;
    // one name per level, as the server's unique index (workspace, parent, name)
    if (_groups.values.any((g) => g.id != groupId && g.parentId == parentId && g.name.toLowerCase() == name.toLowerCase())) {
      throw const StockConfigRefused('name', StockRefusal.nameDuplicate);
    }
    if (parentId != null) {
      final parent = _groups[parentId];
      if (parent == null) throw const StockConfigRefused('parent_id', StockRefusal.groupUnknown);
      if (parent.parentId != null || _childrenOf(groupId).isNotEmpty) throw const StockConfigRefused('parent_id', StockRefusal.depth);
    }
    final changes = Map<String, Object?>.from((body['parameters'] as Map?) ?? const {});
    final next = {...?old?.params};
    for (final e in changes.entries) {
      e.value == null ? next.remove(e.key) : next[e.key] = e.value;
    }
    if ((next['default_purchase_factor_num'] == null) != (next['default_purchase_factor_den'] == null)) {
      throw const StockConfigRefused('default_purchase_factor_num', StockRefusal.factorInvalid);
    }
    if (next['tag_mode'] == 'per_unit' && (next['tracking'] ?? _groups[parentId]?.params['tracking']) != 'serial') {
      throw const StockConfigRefused('tag_mode', StockRefusal.needsSerial);
    }
    return (name: name, parentId: parentId, changes: changes, next: next);
  }

  /// What the change of the group reaches, per changed setting, counted from its lines as the server counts them. A group
  /// that moves under another parent may change every setting.
  Future<({Map<String, GroupImpact> impact, List<GroupPreviewRow> rows})> _effectOf(
    _Group? old,
    String? parentId,
    Map<String, Object?> changes,
    Map<String, Object?> next,
    List<String> reached,
  ) async {
    final moved = old != null && old.parentId != parentId;
    // a proposal reaches no item: it is copied into a new one, never inherited
    bool said(String k) => changes.containsKey(k) && old?.params[k] != changes[k];
    final params = [for (final k in _params) if (moved || said(k)) k];
    final saved = (parent: old?.parentId, params: Map<String, Object?>.of(old?.params ?? const {}));
    final rows = await _linesOf(reached, params, change: () => old
      ?..parentId = parentId
      ..setParams(next), undo: () => old
      ?..parentId = saved.parent
      ..setParams(saved.params));
    int count(String k, ItemGroupEffect effect) =>
        rows.where((r) => r.parameter == k && r.effect == effect).length;
    GroupImpact counted(String k) => GroupImpact(
      affected: count(k, ItemGroupEffect.changes),
      keptOwn: count(k, ItemGroupEffect.keepsOwn),
      skipped: count(k, ItemGroupEffect.cannot),
    );
    return (impact: {for (final k in params) k: counted(k)}, rows: rows);
  }

  /// The settings a group writes into its items; the others are read through it.
  static const _stored = {'tracking', 'shelf_life_days', 'inventory_unit', 'supply_class'};

  /// What a [change] does to the [params] of [items], a line for each that is concerned, in the order the server names
  /// them: what cannot change, what changes, what keeps its own, each by the item's name. [undo] takes the change back.
  Future<List<GroupPreviewRow>> _linesOf(
    List<String> items,
    Iterable<String> params, {
    required void Function() change,
    required void Function() undo,
  }) async {
    final configs = {for (final item in items) item: await _config.item(_workspaceId, item)};
    final names = await _namesOf?.call() ?? const <String, String>{};
    Map<(String, String), Object?> given() => {
      for (final item in items)
        for (final p in params) (item, p): _shown(p, (q) => _fromGroup(item, q)?.value, names),
    };
    final before = given();
    change();
    final after = given();
    undo();
    final rows = [
      for (final item in items)
        for (final p in params)
          ?_lineOf((item: item, config: configs[item], names: names), p, before[(item, p)], after[(item, p)]),
    ];
    const order = [ItemGroupEffect.cannot, ItemGroupEffect.changes, ItemGroupEffect.keepsOwn];
    final place = {for (final (n, r) in rows.indexed) r: n};
    return rows..sort((a, b) {
      final by = order.indexOf(a.effect).compareTo(order.indexOf(b.effect));
      final name = by != 0 ? by : (a.item ?? '').compareTo(b.item ?? '');
      return name != 0 ? name : place[a]!.compareTo(place[b]!);
    });
  }

  /// What happens to [parameter] of one item whose group gives [now] instead of [was]; null where nothing does.
  GroupPreviewRow? _lineOf(
    ({String item, StockItemConfig? config, Map<String, String> names}) of,
    String parameter,
    Object? was,
    Object? now,
  ) {
    // what a group no longer says stays in the item where it was written into it
    if ('$was' == '$now' || (now == null && _stored.contains(parameter))) return null;
    GroupPreviewRow line(ItemGroupEffect effect, Object? held, [String? reason]) => GroupPreviewRow(
      itemId: of.item,
      item: of.names[of.item],
      parameter: parameter,
      effect: effect,
      oldValue: held,
      newValue: now,
      reason: reason,
    );
    final own = _own[of.item];
    if (own?.containsKey(parameter) ?? false) {
      return line(ItemGroupEffect.keepsOwn, _shown(parameter, (q) => own?[q], of.names));
    }
    final held = switch (parameter) {
      'tracking' => of.config?.tracking,
      'inventory_unit' => of.config?.inventoryUnit,
      'shelf_life_days' => of.config?.shelfLifeDays,
      _ => null,
    };
    if (!_countsGoods.contains(parameter)) return line(ItemGroupEffect.changes, was ?? held);
    if ('$held' == '$now') return null;
    return _hasMoved(of.item, of.config)
        ? line(ItemGroupEffect.cannot, held, ItemGroupSkipReason.hasMovements.wire)
        : line(ItemGroupEffect.changes, was ?? held);
  }

  /// How goods are counted and told apart: fixed once they moved.
  static const _countsGoods = {'tracking', 'inventory_unit'};

  /// Whether goods of [item] moved already.
  bool _hasMoved(String item, StockItemConfig? config) {
    final commands = _config;
    return (config?.hasMovements ?? false) || (commands is DemoStockConfigCommands && commands.isFixed(item));
  }

  /// The value [read] gives for [parameter] as the server sends it in a preview: an id with its name, a factor as one
  /// number.
  static Object? _shown(String parameter, Object? Function(String parameter) read, Map<String, String> names) {
    final value = read(parameter);
    final half = RegExp(r'^(.*_factor)_(num|den)$').firstMatch(parameter);
    if (half != null) {
      final num = read('${half[1]}_num'), den = read('${half[1]}_den');
      return num == null || den == null ? null : '$den' == '1' ? '$num' : '$num/$den';
    }
    if (value == null) return null;
    if (parameter == 'deposit_item_id') return {'name': names[value]};
    if (parameter != 'vat_rate_id' && parameter != groupParamPurchaseVat) return value;
    final rate = demoFrenchVatRates.where((r) => r.id == value).firstOrNull;
    return {'name': rate?.label, 'percent': rate?.percent};
  }

  /// Whether a group writes into an item just now: what it writes is not the item's own value.
  bool _writing = false;

  /// As the server: a setting an item of a group is saved with, and that changed, is its own from then on.
  void _keepOwn(StockItemConfig old, StockItemConfig now) {
    if (_writing || _member[now.itemId] == null) return;
    final own = _own[now.itemId] ??= {};
    if (old.tracking != now.tracking) own['tracking'] = now.tracking;
    if (old.shelfLifeDays != now.shelfLifeDays) own['shelf_life_days'] = now.shelfLifeDays;
    if (old.inventoryUnit != now.inventoryUnit) own['inventory_unit'] = now.inventoryUnit;
  }

  /// Writes what the group says into the settings of [itemId], as the server does. Goods that moved keep how they are
  /// counted and told apart.
  Future<void> _store(String itemId) async {
    final config = await _config.item(_workspaceId, itemId);
    if (config == null) return;
    final own = _own[itemId] ?? const <String, Object?>{};
    Object? of(String parameter) => own.containsKey(parameter) ? null : _pick(itemId, parameter).value;
    StockItemConfig told({required bool moved}) => StockItemConfig(
      itemId: itemId, revision: config.revision,
      stockable: config.stockable, purchasable: config.purchasable, sellable: config.sellable,
      inventoryUnit: moved ? config.inventoryUnit : of('inventory_unit') as String? ?? config.inventoryUnit,
      tracking: moved ? config.tracking : of('tracking') as String? ?? config.tracking,
      shelfLifeDays: (of('shelf_life_days') as num?)?.toInt() ?? config.shelfLifeDays,
      units: config.units, codes: config.codes,
    );
    final commands = _config;
    final fixed = config.hasMovements || (commands is DemoStockConfigCommands && commands.isFixed(itemId));
    _writing = true;
    try {
      await _config.saveItem(_workspaceId, told(moved: fixed), newRequestId());
    } finally {
      _writing = false;
    }
  }

  @override
  Future<GroupAssigned> assign(String workspaceId, {required String requestId, required String itemId, required int expectedRevision, required String? groupId, bool apply = true}) async {
    final revision = (await _config.item(workspaceId, itemId))?.revision;
    if (revision == null) throw const StockConfigRefused('item_id', StockRefusal.itemUnknown);
    if (revision != expectedRevision) throw const StockConfigStale();
    if (groupId != null && !_groups.containsKey(groupId)) throw const StockConfigRefused('group_id', StockRefusal.groupUnknown);
    if (_member[itemId] == groupId) return const GroupAssigned(applied: false, affected: 0, skipped: [], unchanged: true);
    final saved = _member[itemId];
    void put(String? group) => group == null ? _member.remove(itemId) : _member[itemId] = group;
    final rows = await _linesOf([itemId], _params, change: () => put(groupId), undo: () => put(saved));
    if (apply) put(groupId);
    if (apply && groupId == null) _own.remove(itemId);
    if (apply && groupId != null) await _store(itemId);
    return GroupAssigned(
      applied: apply,
      affected: rows.where((r) => r.effect == ItemGroupEffect.changes).length,
      skipped: const [],
      unchanged: false,
      rows: apply ? const [] : rows,
    );
  }

  @override
  Future<void> setOverride(String workspaceId, String requestId, ItemOverride change) async {
    final parameter = change.parameter;
    if (!_params.contains(parameter)) throw StockConfigRefused(parameter, StockRefusal.notOverridable);
    final revision = (await _config.item(workspaceId, change.itemId))?.revision;
    if (revision != change.expectedRevision) throw const StockConfigStale();
    final before = _pick(change.itemId, parameter).value;
    if (change.mode == 'set') {
      if (change.value == null) throw StockConfigRefused(parameter, StockRefusal.valueRequired);
      // as the server: a tag per piece needs the item tracked by piece
      if (parameter == 'tag_mode' && change.value == 'per_unit') {
        final tracking = _pick(change.itemId, 'tracking').value ?? (await _config.item(workspaceId, change.itemId))?.tracking;
        if (tracking != 'serial') throw const StockConfigRefused('tag_mode', StockRefusal.needsSerial);
      }
      (_own[change.itemId] ??= {})[parameter] = change.value;
    } else {
      _own[change.itemId]?.remove(parameter);
      await _store(change.itemId);
    }
    _history.insert(0, GroupHistoryRow(at: _now(), itemId: change.itemId, parameter: parameter, oldValue: before, newValue: _pick(change.itemId, parameter).value, affected: 1, keptOwn: 0, skipped: 0));
  }

  @override
  Future<void> delete(String workspaceId, {required String requestId, required String groupId, required int expectedRevision}) async {
    final g = _groups[groupId];
    if (g == null) throw const StockConfigRefused('group_id', StockRefusal.groupUnknown);
    if (g.revision != expectedRevision) throw const StockConfigStale();
    if (_childrenOf(groupId).isNotEmpty) throw const StockConfigRefused('group_id', StockRefusal.hasSubgroups);
    if (_member.containsValue(groupId)) throw const StockConfigRefused('group_id', StockRefusal.inUse);
    _groups.remove(groupId);
  }

  /// How [itemId] is followed, its groups counted: its tracking and its tag mode; null for an item configured nowhere.
  Future<({String tracking, String tagMode})?> trackingOf(String itemId) async {
    if (await _config.item(_workspaceId, itemId) == null) return null;
    final params = (await effective(_workspaceId, itemId)).params;
    String said(String key) => params[key]?.value as String? ?? 'none';
    return (tracking: said('tracking'), tagMode: said('tag_mode'));
  }

  @override
  Future<ItemEffective> effective(String workspaceId, String itemId) async {
    final config = await _config.item(workspaceId, itemId);
    if (config == null) throw const StockConfigRefused('item_id', StockRefusal.itemUnknown);
    final own = {'tracking': config.tracking, 'shelf_life_days': config.shelfLifeDays, 'inventory_unit': config.inventoryUnit};
    final out = <String, EffectiveParam>{};
    for (final p in _params) {
      final picked = _pick(itemId, p);
      final since = picked.source == 'none' ? null : _history.where((h) => (picked.source == 'item' ? h.itemId == itemId : h.groupId == _member[itemId]) && h.parameter == p).map((h) => h.at).firstOrNull;
      out[p] = EffectiveParam(value: picked.source == 'none' ? own[p] : picked.value, source: picked.source, group: picked.group, since: since);
    }
    return ItemEffective(itemId: itemId, groupId: _member[itemId], params: out, problems: const []);
  }

  @override
  Future<Map<String, ItemRates>> ratesInForce(String workspaceId) async => {
    for (final item in {..._member.keys, ..._own.keys})
      if (_pick(item, 'vat_rate_id').value != null || _pick(item, groupParamPurchaseVat).value != null)
        item: (sale: _pick(item, 'vat_rate_id').value as String?, purchase: _pick(item, groupParamPurchaseVat).value as String?),
  };

  @override
  Future<List<GroupHistoryRow>> history(String workspaceId, {String? groupId, String? itemId, int limit = 50}) async => [
    for (final h in _history)
      if ((groupId == null || h.groupId == groupId) && (itemId == null || h.itemId == itemId)) h,
  ].take(limit).toList();
}
