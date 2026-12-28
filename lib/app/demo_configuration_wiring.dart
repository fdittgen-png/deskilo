// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Applying a ready-made configuration in the Demo: its rows go where the Demo keeps such rows, through the ports the pages
// use, so that they stand on the timetable, in the services and in the stock like any other.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show SupplyClass;
import 'package:flutter_riverpod/flutter_riverpod.dart' show Ref;

import '../features/money/domain/service_item.dart';
import '../features/money/providers/money_queries_providers.dart';
import '../features/money/providers/service_category_providers.dart';
import '../features/profile/providers/personal_appearance_providers.dart';
import '../features/sessions/domain/session_products.dart';
import '../features/sessions/providers/session_product_providers.dart';
import '../features/sessions/providers/session_resource_providers.dart';
import '../features/stock/domain/item_groups.dart';
import '../features/stock/domain/stock_config.dart';
import '../features/stock/domain/stock_drafts.dart';
import '../features/stock/domain/workspace_units.dart';
import '../features/stock/providers/stock_providers.dart';
import '../features/stock/providers/workspace_units_providers.dart';
import '../features/workspace/domain/configuration_refusal.dart';
import '../features/workspace/domain/deployment.dart';
import '../features/workspace/domain/workspace_feature.dart';
import '../features/workspace/domain/workspace_template.dart';
import '../features/workspace/providers/workspace_providers.dart';

/// What the Demo does with a configuration that is applied to the open business. The stores are read through [ref] when
/// that happens: they are not there yet when the workspaces are.
Future<TemplateApplyResult> Function(String workspaceId, StoredConfiguration configuration) demoConfigurationKeeper(
  Ref ref,
) => (id, configuration) async =>
    TemplateApplyResult(refused: await _DemoConfigurationWriter(ref, id, configuration).write());

/// The language whoever looks at the Demo reads the app in, asked anew each time.
String Function() demoReaderLanguage(Ref ref) => () => ref.read(shownLanguageCodeProvider);

/// Writes one configuration into one business of the Demo. A row the business has under its name, in any language, stays
/// as it is, so that applying it again changes nothing.
class _DemoConfigurationWriter {
  _DemoConfigurationWriter(this._ref, this._business, this._from);

  final Ref _ref;
  final String _business;
  final StoredConfiguration _from;

  /// The id in the business of each row written or found, by the key the configuration ties its rows with.
  final Map<String, String> _made = {};

  final List<ConfigurationRefusal> _left = [];

  /// The parts the Demo has a place for.
  static const _kept = {
    DeploymentEntity.classRooms,
    DeploymentEntity.activities,
    DeploymentEntity.units,
    DeploymentEntity.itemGroups,
    DeploymentEntity.services,
    DeploymentEntity.passes,
  };

  /// Writes it, what others refer to first, and answers what stayed out: the parts without a place, the open prices.
  Future<List<ConfigurationRefusal>> write() async {
    await _rooms();
    await _activities();
    await _units();
    await _groups();
    await _services();
    await _passes();
    return [
      for (final entity in _from.entities)
        if (!_kept.contains(DeploymentEntity.fromWire(entity)))
          ConfigurationRefusal(entity: entity, code: ConfigurationRefusalCode.unknownHere),
      ..._left,
    ];
  }

  /// A request id that is the same each time this row is applied to this business.
  String _request(ConfigurationRow row) => '${_from.id}:$_business:${row.key}';

  /// Names the row [name] of [entity] as left out for [code].
  void _leave(DeploymentEntity entity, ConfigurationRefusalCode code, String name) =>
      _left.add(ConfigurationRefusal(entity: entity.wire, code: code, name: name));

  /// The ids of the rows [keys] refers to that are in the business.
  List<String> _idsOf(List<String> keys) => [for (final key in keys) ?_made[key]];

  Future<void> _rooms() async {
    final port = _ref.read(sessionResourceRepositoryProvider);
    for (final row in _from.rows(ConfigurationTable.rooms)) {
      final name = row.name;
      final held = (await port.rooms(_business)).where((r) => _from.sameName(r.name, name)).firstOrNull;
      final room = held ??
          await port.saveRoom(_business, (name: name, kind: '', capacity: row.capacity ?? 1, place: null));
      _made[row.key] = room.id;
    }
  }

  Future<void> _activities() async {
    final port = _ref.read(serviceCategoryRepositoryProvider);
    for (final row in _from.rows(ConfigurationTable.activities)) {
      final label = row.name;
      final held = (await port.categories(_business)).where((c) => _from.sameName(c.label, label)).firstOrNull;
      final rooms = _idsOf(row.rooms);
      final activity = held ??
          await port.save(
            _business,
            label: label,
            sortOrder: row.sortOrder,
            activity: {if (rooms.isNotEmpty) 'room_ids': rooms},
            requestId: _request(row),
          );
      _made[row.key] = activity.id;
    }
  }

  Future<void> _units() async {
    final port = _ref.read(workspaceUnitsProvider);
    for (final row in _from.rows(ConfigurationTable.units)) {
      if ((await port.units(_business)).any((u) => u.code == row.code)) continue;
      await port.save(
        _business,
        requestId: _request(row),
        draft: MeasureUnitDraft(
          code: row.code,
          label: row.name,
          dimension: UnitDimension.fromWire(row.dimension),
          factorNum: row.factorNum,
          factorDen: row.factorDen,
          sortOrder: row.sortOrder,
        ),
      );
    }
  }

  Future<void> _groups() async {
    final port = _ref.read(itemGroupsProvider);
    for (final row in _from.rows(ConfigurationTable.groups)) {
      final name = row.name;
      final held = (await port.groups(_business)).where((g) => _from.sameName(g.name, name)).firstOrNull;
      final id = held?.id ??
          (await port.save(
            _business,
            requestId: _request(row),
            groupId: _request(row),
            expectedRevision: 0,
            body: ItemGroupDraft(name: name, parentId: null, parameters: const {}),
          )).groupId;
      _made[row.key] = id;
    }
  }

  Future<List<ServiceItem>> _catalogue() =>
      _ref.read(commercialTermsProvider).fetchServices(_business, includeInactive: true);

  /// Writes the services and the articles; a business that uses neither services nor purchases makes none.
  Future<void> _services() async {
    final on = await _ref.read(enabledFeaturesProvider.future);
    final makes = on.contains(WorkspaceFeature.services) || on.contains(WorkspaceFeature.purchaseOrders);
    for (final row in _from.rows(ConfigurationTable.services)) {
      var held = (await _catalogue()).where((s) => _from.sameName(s.name, row.name)).firstOrNull;
      if (held == null && !makes) {
        _leave(DeploymentEntity.services, ConfigurationRefusalCode.feature, row.name);
        continue;
      }
      held ??= await _service(row, row.name);
      _made[row.key] = held.id;
      if (held.priceCents == 0) _leave(DeploymentEntity.services, ConfigurationRefusalCode.price, held.name);
    }
  }

  /// Makes the service or the article [row], switched off: it has no price yet.
  Future<ServiceItem> _service(ConfigurationRow row, String name) async {
    final terms = _ref.read(commercialTermsProvider);
    final supply = SupplyClass.fromWire(row.supplyClass ?? SupplyClass.property.wire);
    final goods = row.stockable;
    final id = goods
        ? await _article(row, name)
        : (await terms.createService(
            _business,
            name: name,
            priceCents: 0,
            supplyClass: supply,
            requestId: _request(row),
          )).id;
    final made = (await _catalogue()).firstWhere((s) => s.id == id);
    final activities = await _ref.read(serviceCategoryRepositoryProvider).categories(_business);
    final category = activities.where((c) => c.id == _made[row.activity]).firstOrNull;
    return terms.updateService(
      made,
      ServiceChange(
        active: false,
        supplyClass: supply,
        details: ServiceDetails(
          durationMinutes: row.durationMinutes,
          category: category?.label ?? '',
          categoryId: category?.id ?? '',
        ),
        session: goods ? null : ServiceSessionFacts.fromRow(row.stored),
      ),
    );
  }

  /// Makes the article [row] with the packages it is bought in and its group, and answers its id.
  Future<String> _article(ConfigurationRow row, String name) async {
    final stock = _ref.read(stockConfigCommandsProvider);
    final id = (await stock.createItem(
      _business,
      NewStockItemDraft(
        name: name,
        priceCents: 0,
        inventoryUnit: row.inventoryUnit,
        sellable: row.sellable,
        purchasable: row.purchasable,
      ),
      _request(row),
    )).id;
    final packages = [
      for (final unit in _from.rows(ConfigurationTable.packages))
        if (unit.item == row.key)
          StockUnitDraft(
            unit: unit.unit,
            factorNum: unit.factorNum,
            factorDen: unit.factorDen,
            defaultPurchase: unit.boughtIn,
            defaultSale: unit.soldIn,
          ),
    ];
    final config = (await stock.item(_business, id))!;
    if (packages.isNotEmpty) {
      await stock.saveItem(
        _business,
        StockItemConfig(
          itemId: id,
          revision: config.revision,
          stockable: true,
          purchasable: config.purchasable,
          sellable: config.sellable,
          inventoryUnit: config.inventoryUnit,
          tracking: config.tracking,
          shelfLifeDays: config.shelfLifeDays,
          units: packages,
          codes: config.codes,
        ),
        '${_request(row)}:packages',
      );
    }
    if (_made[row.group] case final group?) {
      await _ref.read(itemGroupsProvider).assign(
        _business,
        requestId: '${_request(row)}:group',
        itemId: id,
        expectedRevision: (await stock.item(_business, id))!.revision,
        groupId: group,
      );
    }
    return id;
  }

  Future<void> _passes() async {
    final port = _ref.read(sessionProductRepositoryProvider);
    for (final row in _from.rows(ConfigurationTable.passes)) {
      final name = row.name;
      final kind = SessionProductKind.of(row.kind);
      if (kind == null) {
        _leave(DeploymentEntity.passes, ConfigurationRefusalCode.unknownHere, name);
        continue;
      }
      var held = (await port.products(_business)).where((p) => _from.sameName(p.name, name)).firstOrNull;
      if (held == null) {
        final made = await port.saveProduct(
          _business,
          SessionProductDraft(
            kind: kind,
            name: name,
            priceMinor: 0,
            currency: _ref.read(currentWorkspaceProvider).value?.currencyCode ?? '',
            sessions: row.sessions,
            validityDays: row.validityDays,
            quota: row.quota,
            quotaPeriod: SessionQuotaPeriod.values.where((p) => p.name == row.quotaPeriod).firstOrNull,
            categoryIds: {..._idsOf(row.activities)},
          ),
        );
        held = await port.setProductActive(_business, made.id, active: false, expectedRevision: made.revision);
      }
      if (held.priceMinor == 0) _leave(DeploymentEntity.passes, ConfigurationRefusalCode.price, held.name);
    }
  }
}
