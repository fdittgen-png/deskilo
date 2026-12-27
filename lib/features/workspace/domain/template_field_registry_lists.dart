// SPDX-License-Identifier: AGPL-3.0-or-later

part of 'template_field_registry.dart';

/// The rows of the lists a business sets up beside its services: goods,
/// customers, terms, charges, guest passes and the prices of places. Each is
/// told by its key; a place is told by its path in the plan.
List<TemplateFieldSpec> _listRows() => [
      ..._list('unit_conversions', 'units', 'from_unit', {_text: ['from_unit', 'to_unit'], _int: ['factor_num', 'factor_den']}),
      ..._list('item_groups', 'item_groups', 'name', {_text: [
        'name', 'tracking', 'tag_mode', 'inventory_unit', 'default_purchase_unit', 'default_receive_unit', 'default_sale_unit',
        'supply_class', 'price_rounding', 'weight_basis', 'currency', 'parent', 'vat_rate', 'purchase_vat_rate',
        'reorder_point_default', 'reorder_quantity_default',
        ], _int: [
        'shelf_life_days', 'default_purchase_factor_num', 'default_purchase_factor_den', 'default_receive_factor_num',
        'default_receive_factor_den', 'default_sale_factor_num', 'default_sale_factor_den', 'target_margin_bps',
        'count_every_days', 'min_age',
        ], _cents: ['default_sale_price_cents'], _bool: ['sold_by_weight']}, refs: {'parent': 'item_groups.row_key', 'vat_rate': 'vat_rates.label', 'purchase_vat_rate': 'vat_rates.label'}),
      ..._list('item_units', 'services', 'unit', {_text: ['item', 'unit', 'base', 'currency'], _int: ['factor_num', 'factor_den'],
        _cents: ['price_cents'], _bool: ['default_purchase', 'default_sale']}, refs: {'item': 'services.row_key'}),
      ..._list('item_dimensions', 'item_variants', 'name', {_text: ['name'], _bool: ['active']}),
      ..._list('item_dimension_values', 'item_variants', 'label', {_text: ['label', 'dimension'], _bool: ['active']}, refs: {'dimension': 'item_dimensions.row_key'}),
      ..._list('item_variants', 'item_variants', 'row_key', {_text: ['item', 'currency'], _cents: ['price_cents'], _bool: ['active'],
        TemplateFieldType.list: ['values']}, refs: {'item': 'services.row_key', 'values': 'item_dimension_values.row_key'}),
      ..._list('expense_categories', 'expense_categories', 'label', {_text: ['label', 'code', 'country', 'vat_rate_percent', 'deductible_percent'], _int: ['sort_order'], _bool: ['built_in']}),
      ..._list('customer_groups', 'customer_groups', 'code', {_text: ['code', 'name']}),
      ..._list('payment_term_profiles', 'payment_terms', 'label', {_text: ['label', 'code', 'currency', 'discount_percent', 'late_penalty_rate'],
        _int: ['sort_order', 'due_days', 'discount_days'], _cents: ['recovery_indemnity_minor'],
        _bool: ['built_in', 'is_default', 'end_of_month'], TemplateFieldType.map: ['clauses']}),
      ..._list('charge_codes', 'charge_codes', 'code', {_text: ['code', 'label', 'vat_mode', 'auto', 'currency', 'vat_rate'],
        _cents: ['amount_minor', 'free_from_minor'], _bool: ['active']}, refs: {'vat_rate': 'vat_rates.label'}),
      ..._list('guest_pass_offers', 'guest_passes', 'name', {_text: ['name', 'unit', 'currency', 'vat_rate'],
        _cents: ['price_cents'], _bool: ['active']}, refs: {'vat_rate': 'vat_rates.label'}),
      ..._row('session_settings', 'session_settings', 'generate_weeks_ahead', {'generate_weeks_ahead': _int}),
      ..._list('price_rule_lines', 'price_rules', 'place', {_text: ['unit', 'mode', 'currency', 'place', 'product', 'class_room'],
        _int: ['from_units', 'to_units'], _cents: ['price_minor'], _bool: ['active']}, refs: {'product': 'session_entitlement_products.row_key', 'class_room': 'session_rooms.row_key'}),
      ..._list('price_rule_fallbacks', 'price_rules', 'place', {_text: ['place']}),
      ..._list('space_rental_fees', 'space_rental', 'place', {_text: ['unit', 'currency', 'place'], _cents: ['fee_cents']}),
    ];

/// One list by the types of its columns; every row carries its key.
List<TemplateFieldSpec> _list(String table, String entity, String key, Map<TemplateFieldType, List<String>> columns,
        {Map<String, String> refs = const {}}) =>
    _row(table, entity, key, {
      'row_key': _text,
      for (final MapEntry(key: type, value: names) in columns.entries)
        for (final name in names) name: type,
    }, refs: refs);
