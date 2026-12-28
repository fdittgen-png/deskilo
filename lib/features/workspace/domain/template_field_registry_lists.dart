// SPDX-License-Identifier: AGPL-3.0-or-later

/// The columns of one list a configuration carries, as the registry of the
/// fields reads them; its rows are told by their key as well.
class TemplateListFields {
  const TemplateListFields(this.table,
      {required this.entity, required this.key, required this.columns, this.refs = const {}, this.keyed = true});

  /// The table the rows stand in.
  final String table;

  /// The part of a configuration that carries it.
  final String entity;

  /// The column a person tells a row by.
  final String key;

  /// The columns by the name of their type.
  final Map<String, List<String>> columns;

  /// The columns that refer to a row of another table, and what they name.
  final Map<String, String> refs;

  /// Whether each row carries a key of its own; a list of one row has none.
  final bool keyed;
}

/// The lists a business sets up beside its services: goods, customers, terms,
/// charges, guest passes and the prices of places. A place is told by its path
/// in the plan.
const List<TemplateListFields> templateLists = [
  TemplateListFields('unit_conversions', entity: 'units', key: 'from_unit', columns: {'text': ['from_unit', 'to_unit'], 'integer': ['factor_num', 'factor_den']}),
  TemplateListFields('item_groups', entity: 'item_groups', key: 'name', columns: {'text': [
    'name', 'tracking', 'tag_mode', 'inventory_unit', 'default_purchase_unit', 'default_receive_unit', 'default_sale_unit',
    'supply_class', 'price_rounding', 'weight_basis', 'currency', 'parent', 'vat_rate', 'purchase_vat_rate',
    'reorder_point_default', 'reorder_quantity_default',
    ], 'integer': [
    'shelf_life_days', 'default_purchase_factor_num', 'default_purchase_factor_den', 'default_receive_factor_num',
    'default_receive_factor_den', 'default_sale_factor_num', 'default_sale_factor_den', 'target_margin_bps',
    'count_every_days', 'min_age',
    ], 'cents': ['default_sale_price_cents'], 'boolean': ['sold_by_weight']}, refs: {'parent': 'item_groups.row_key', 'vat_rate': 'vat_rates.label', 'purchase_vat_rate': 'vat_rates.label'}),
  TemplateListFields('item_units', entity: 'services', key: 'unit', columns: {'text': ['item', 'unit', 'base', 'currency'], 'integer': ['factor_num', 'factor_den'],
    'cents': ['price_cents'], 'boolean': ['default_purchase', 'default_sale']}, refs: {'item': 'services.row_key'}),
  TemplateListFields('item_dimensions', entity: 'item_variants', key: 'name', columns: {'text': ['name'], 'boolean': ['active']}),
  TemplateListFields('item_dimension_values', entity: 'item_variants', key: 'label', columns: {'text': ['label', 'dimension'], 'boolean': ['active']}, refs: {'dimension': 'item_dimensions.row_key'}),
  TemplateListFields('item_variants', entity: 'item_variants', key: 'row_key', columns: {'text': ['item', 'currency'], 'cents': ['price_cents'], 'boolean': ['active'],
    'list': ['values']}, refs: {'item': 'services.row_key', 'values': 'item_dimension_values.row_key'}),
  TemplateListFields('expense_categories', entity: 'expense_categories', key: 'label', columns: {'text': ['label', 'code', 'country', 'vat_rate_percent', 'deductible_percent'], 'integer': ['sort_order'], 'boolean': ['built_in']}),
  TemplateListFields('customer_groups', entity: 'customer_groups', key: 'code', columns: {'text': ['code', 'name']}),
  TemplateListFields('payment_term_profiles', entity: 'payment_terms', key: 'label', columns: {'text': ['label', 'code', 'currency', 'discount_percent', 'late_penalty_rate'],
    'integer': ['sort_order', 'due_days', 'discount_days'], 'cents': ['recovery_indemnity_minor'],
    'boolean': ['built_in', 'is_default', 'end_of_month'], 'map': ['clauses']}),
  TemplateListFields('charge_codes', entity: 'charge_codes', key: 'code', columns: {'text': ['code', 'label', 'vat_mode', 'auto', 'currency', 'vat_rate'],
    'cents': ['amount_minor', 'free_from_minor'], 'boolean': ['active']}, refs: {'vat_rate': 'vat_rates.label'}),
  TemplateListFields('guest_pass_offers', entity: 'guest_passes', key: 'name', columns: {'text': ['name', 'unit', 'currency', 'vat_rate'],
    'cents': ['price_cents'], 'boolean': ['active']}, refs: {'vat_rate': 'vat_rates.label'}),
  TemplateListFields('session_settings', entity: 'session_settings', key: 'generate_weeks_ahead', columns: {'integer': ['generate_weeks_ahead']}, keyed: false),
  TemplateListFields('price_rule_lines', entity: 'price_rules', key: 'place', columns: {'text': ['unit', 'mode', 'currency', 'place', 'product', 'class_room'],
    'integer': ['from_units', 'to_units'], 'cents': ['price_minor'], 'boolean': ['active']}, refs: {'product': 'session_entitlement_products.row_key', 'class_room': 'session_rooms.row_key'}),
  TemplateListFields('price_rule_fallbacks', entity: 'price_rules', key: 'place', columns: {'text': ['place']}),
  TemplateListFields('space_rental_fees', entity: 'space_rental', key: 'place', columns: {'text': ['unit', 'currency', 'place'], 'cents': ['fee_cents']}),
];
