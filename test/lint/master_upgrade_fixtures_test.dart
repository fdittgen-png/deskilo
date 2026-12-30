// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4540 — a migration that changes the shape of a master and carries its rows has a kept upgrade fixture.
//
// A master (the units, the expense categories, the cash reasons, the label formats, the payment-term
// profiles, every card of the Master data page) changes shape when a migration creates or alters its table
// and writes its rows: a typed text becomes a record, a setting's words become reasons, a free value becomes
// a governed id. A rolled-back probe proves such an upgrade once; a kept fixture proves it on every run:
// rows in the shape before (the odd ones too: a word typed twice, a blank, a value no record matches), the
// upgrade, and assertions that nothing an owner entered is lost.
//
// This lint names each master's tables and, for every migration from 0961 on that creates or alters one of
// them and writes master rows, what proves the upgrade:
//   * a fixture: a pgTAP file whose `-- BEGIN UPGRADE <migration>` … `-- END UPGRADE` blocks are that
//     migration's own text, verbatim (so the fixture runs the real upgrade, not a copy that drifted), or an
//     archive seed that scripts/upgrade_equivalence_check.sh stages before the migration runs;
//   * no owner rows: the table is new and its writes are its commands or built-in rows (why, in words);
//   * owed: the fixture is still to be written. The owed ones only fall.
// A new migration that changes a master's shape is refused until it is named here. 0961 is the first with a
// kept fixture (#4499, supabase/restore/archive_seed_0960.sql); the history before it is not reopened.
import 'dart:io';

import 'package:deskilo/app/master_data/master_data_kinds.dart';
import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';

/// The tables that hold each master's records, by [MasterDataKind] name.
const Map<String, List<String>> _masterTables = {
  'units': ['workspace_units', 'item_units', 'unit_conversions'],
  'vatRates': ['vat_rates'],
  'items': ['services'],
  'itemGroups': ['item_groups'],
  'services': ['services'],
  'places': ['stock_locations'],
  'tills': ['counter_tills', 'till_layouts'],
  'cashReasons': ['counter_cash_reasons'],
  'tillCategories': ['till_categories'],
  'devices': ['till_terminals'],
  'suppliers': ['suppliers'],
  'supplierContactRoles': ['supplier_contact_roles'],
  'customers': ['members'],
  'customerGroups': ['customer_groups'],
  'deliveryCharges': ['charge_codes'],
  'expenseCategories': ['expense_categories'],
  'serviceCategories': ['service_categories'],
  'sessionRooms': ['session_rooms', 'session_room_kinds'], // #3630
  'sessionProducts': ['session_entitlement_products'], // #3633
  'useCatalogue': ['session_entitlement_products'], // #4718 the one catalogue (1116)
  'dayPackages': ['packages'], // #4653
  'carnets': ['credit_products'],
  'feeBands': ['fee_bands'],
  'sessionPractitioners': [
    'session_practitioners', 'session_practitioner_services', 'session_practitioner_hours', // #3630
    'session_practitioner_engagements', // #4352
  ],
  'sessionTimetable': ['session_timetable_entries', 'session_timetable_exceptions', 'session_settings'], // #3631
  'accountingExportProfiles': ['accounting_export_profiles'],
  'retentionPolicies': ['retention_policies'],
  'dataStores': ['privacy_data_stores'],
  'vatFilingProfiles': ['vat_filing_profiles'],
  'paymentTermProfiles': ['payment_term_profiles'],
  'numberSequences': ['number_sequences'], // #4996
  'bankAccounts': ['bank_accounts'],
  'chartOfAccounts': ['book_accounts', 'book_mappings'], // #4645
  'spaceRentalFees': ['space_rental_fees'], // #4690
  'sites': ['sites'],
  // #4523 — not a card (no business edits it): the governed ids an item's or a group's label format names
  'labelFormats': ['label_formats'],
};

/// The masters above that have no card of their own.
const Set<String> _withoutCard = {'labelFormats'};

const int _floor = 961;

sealed class _Proof {
  const _Proof();
}

final class _Fixture extends _Proof {
  const _Fixture(this.path);
  final String path;
}

final class _NoOwnerRows extends _Proof {
  const _NoOwnerRows(this.why);
  final String why;
}

final class _Owed extends _Proof {
  const _Owed(this.what);
  final String what;
}

/// Every migration from [_floor] on that changes a master's shape and writes its rows, and what proves it.
const Map<String, _Proof> _shapeChanges = {
  // the words a public page is found by get their form without accents, on the pages that exist too
  '1555_search_without_accents.sql': _Fixture(
    'supabase/tests/database/search_without_accents.sql',
  ),
  // a pass whose invoice was cancelled as a whole ends, also in a business at rest
  '1556_classes_and_memberships_say_what_is_true.sql': _Fixture(
    'supabase/tests/database/1556_classes_and_memberships.sql',
  ),
  // a business that exists gets the first day of its next month as the first one counted by the time booked on it
  '1551_whole_day_counts_two_half_days.sql': _Fixture(
    'supabase/tests/database/1551_whole_day_money.sql',
  ),
  '1545_the_join_decision_lets_in.sql': _NoOwnerRows(
    'a check of the members table lets one state more keep its customer group, so every row that exists passes it; no row is '
    'written, the writes of master tables in the file are those of commands and of the decision on a request',
  ),
  // a hired room that was over and not charged because of an employment is marked, so that it stays without a charge
  '1530_agreed_room_price_stays.sql': _Fixture(
    'supabase/tests/database/954_agreed_hire_price_stays.sql',
  ),
  // a matrix of rights kept in another form is written as the rights it was read as
  '1521_role_changes_read_afterwards.sql': _Fixture(
    'supabase/tests/database/1516_role_changes_read_afterwards.sql',
  ),
  // a server with more than forty businesses starts with ten more than it holds
  '1488_room_for_businesses.sql': _Fixture(
    'supabase/tests/database/1488_room_for_businesses.sql',
  ),
  '1465_supplier_saved_as_seen.sql': _NoOwnerRows(
    'a new column on the suppliers and on their contacts that says when each of their values was last changed, empty for every '
    'row that exists; the writes are the saves of a supplier, its terms and its contacts',
  ),
  // every floor that exists gets its first row, with its present site, marked as taken over
  '1460_floor_site_history.sql': _Fixture(
    'supabase/tests/database/1460_floor_site_history.sql',
  ),
  // the fees of a month that was closed or handed out keep their posting
  '1457_provider_fee_vat.sql': _Fixture(
    'supabase/tests/database/1457_provider_fee_vat.sql',
  ),
  '1456_teacher_invoice_replaces_bill.sql': _NoOwnerRows(
    'one empty column on the suppliers, the choice whether a confirmed fee statement writes a bill, where empty means the '
    'setting of the business as before; the only write is the save of a fee, which sets it when a person chose',
  ),
  '1450_one_place.sql': _NoOwnerRows(
    'two empty columns on the storage places, where one stands, and a check of the class rooms that lets a meeting room pass '
    'as well, so every row that exists passes it; the writes are the save of a storage place and the deletion of a place',
  ),
  '1441_records_join.sql': _NoOwnerRows(
    'the members table gets one empty column, which record a record was joined into; no row is written by the file, the '
    'writes of master tables in it are those of the commands that join, separate and erase',
  ),
  '1433_former_member_customer.sql': _NoOwnerRows(
    'a check of the members table lets one state more keep its customer group, so every row that exists passes it; no row is '
    'written, the writes of master tables in the file are those of commands it states again',
  ),
  // a server that lost the read right of the personal home gets it back, and nothing else is opened
  '1431_public_read_rights.sql': _Fixture(
    'supabase/tests/database/1431_public_read_rights.sql',
  ),
  '1422_item_saved_as_seen.sql': _NoOwnerRows(
    'a new column on the items that says when each of their values was last changed, empty for every row that exists; its '
    'one write is the save of an item',
  ),
  // a business that rents places out with the pages of money switched off is marked and goes on as before
  '1413_feature_records.sql': _Fixture(
    'supabase/tests/database/1413_feature_records.sql',
  ),
  '1410_customer_becomes_member.sql': _NoOwnerRows(
    'a check on the members that lets a group stay with more of them, so every row that exists passes; the one write is '
    'the command that makes a customer a member',
  ),
  // an item that is on a purchase order, on a bill or has a supplier's number is marked as bought, whatever it said
  // a link of any form becomes the marked group of its business
  '1468_whatsapp_groups.sql': _Fixture(
    'supabase/tests/database/1468_whatsapp_groups_upgrade.sql',
  ),
  '1414_item_sold_and_bought.sql': _Fixture(
    'supabase/tests/database/1414_item_sold_and_bought.sql',
  ),
  // a business that works with a function whose need is off is marked and goes on as before
  '1409_feature_also_needs.sql': _Fixture(
    'supabase/tests/database/1409_feature_also_needs.sql',
  ),
  '1395_delivery_charges.sql': _NoOwnerRows(
    'the table of the delivery charges is new, so no business has a row in it; its writes are the save of a charge',
  ),
  '1394_session_activities.sql': _NoOwnerRows(
    'new columns on the categories of services, empty for every row that exists; their write is the save of a category',
  ),
  // the built-in category of bank charges comes only where a business has none of that name, and no category changes
  '1378_bank_line_without_bill.sql': _Fixture(
    'supabase/tests/database/1378_upgrade_bank_charges_category.sql',
  ),
  // the kinds of rooms typed on rooms and services become a list, and each keeps its kind
  '1366_room_kinds.sql': _Fixture(
    'supabase/tests/database/899_room_kinds.sql',
  ),
  // a live recurring cost keeps every period it has written and continues on the day of its series
  '1365_recurring_cost_dates.sql': _Fixture(
    'supabase/tests/database/1365_recurring_cost_dates.sql',
  ),
  // whoever was marked as employed is employed since a day nobody knows
  '1356_employment_terms.sql': _Fixture(
    'supabase/tests/database/899_employment_terms.sql',
  ),
  // the customers and members from before keep their rows and start in no group
  '1283_customer_groups_partial_delivery.sql': _Fixture(
    'supabase/tests/database/884_upgrade_customer_groups.sql',
  ),
  '1280_national_channel_authorisation.sql': _Fixture(
    'supabase/tests/database/955_national_channel_authorisation.sql',
  ),
  '1253_one_time_customer.sql': _NoOwnerRows(
    'a new column on the customers (one_time), false for every row that exists; its writes are the order\'s save, '
    'which marks the customer it makes, and keep_one_time_customer_v1, which clears the mark',
  ),
  '1116_use_catalogue.sql': _Fixture(
    'supabase/tests/database/718_use_catalogue.sql',
  ),
  '1107_supplier_party_link.sql': _NoOwnerRows(
    '#3855 a new empty column on the suppliers (person_id); its writes are the link commands and erasure',
  ),
  '0961_item_units_from_master_data.sql': _Fixture(
    'supabase/restore/archive_seed_0960.sql',
  ),
  '0963_package_units.sql': _Owed(
    '#4479 typed packaging names become the package dimension',
  ),
  '0968_unit_conversions.sql': _Owed(
    '#4479 the item units\' factors become defined conversions',
  ),
  '0984_till_terminal_enrollment.sql': _NoOwnerRows(
    '#4454 a new table; its writes are the enrolment commands',
  ),
  '0987_bank_accounts.sql': _Owed(
    '#4496 the names on the bank statements become accounts',
  ),
  '0990_conversion_provenance_and_unece_list.sql': _Owed(
    '#4479 conversions marked authored, units given their official codes',
  ),
  '0991_item_unit_children_follow_rename.sql': _Fixture(
    'supabase/restore/archive_seed_0960.sql',
  ),
  '0997_cash_denominations.sql': _NoOwnerRows(
    '#4511 a new column on the tills, empty; its write is the denominations command',
  ),
  '0998_expense_categories.sql': _Fixture(
    'supabase/tests/database/634_upgrade_expense_categories.sql',
  ),
  '0999_counter_cash_reasons.sql': _Fixture(
    'supabase/tests/database/635_upgrade_counter_cash_reasons.sql',
  ),
  '1003_supplier_contacts.sql': _NoOwnerRows(
    '#4518 new tables with built-in roles, three new empty columns on the suppliers; the writes are commands',
  ),
  '1008_label_formats.sql': _Fixture(
    'supabase/tests/database/641_upgrade_label_formats.sql',
  ),
  '1013_payment_term_profiles.sql': _Fixture(
    'supabase/tests/database/642_upgrade_payment_term_profiles.sql',
  ),
  '1015_group_tax_defaults_and_receive_unit.sql': _Owed(
    '#4479 an item that only mirrored its group\'s sale VAT follows the group',
  ),
  '1018_service_categories.sql': _Owed(
    '#4529 the services\' category texts become records',
  ),
  '1019_till_categories.sql': _Owed(
    '#4530 the groups\' and items\' till category words become codes',
  ),
  '1025_reason_codes.sql': _Owed(
    '#4537 the built-in reasons gain the price and stock-count uses',
  ),
  '1027_accounting_export_profiles.sql': _NoOwnerRows(
    '#4532 a new table; its writes are the save and retire commands',
  ),
  '1036_privacy_records.sql': _NoOwnerRows(
    '#4534 two new tables and the optional policy column of a hold; their writes are the save and retire commands',
  ),
  '1038_vat_filing_profiles.sql': _NoOwnerRows(
    '#4533 a new table; its writes are the save and retire commands',
  ),
  '1054_counter_till_receipt_offer.sql': _NoOwnerRows(
    '#4366 a new column on the tills, empty; its write is the receipt-offer command',
  ),
  '1056_counter_cash_reasons_keep_every_word.sql': _NoOwnerRows(
    '#4554 a check widened and the seed restated; the words it keeps are carried by 0999, proven by 635',
  ),
  '1061_till_board_pending_payment.sql': _NoOwnerRows(
    '#4455 two new empty columns on the boards; their write is the board\'s own report command',
  ),
  '1063_counter_till_drawer_transport.sql': _NoOwnerRows(
    '#4368 a new column on the tills, empty; its write is the drawer-transport command',
  ),
  '1084_counter_selling_place.sql': _NoOwnerRows(
    '#4668 a new column on the tills, empty; its write is counter_till_save_v2',
  ),
  '1096_item_promotions.sql': _NoOwnerRows(
    '#4681 new columns on the items, empty: no item is on promotion until its owner writes one in the item sheet',
  ),
  '1138_till_board_kiosk.sql': _NoOwnerRows(
    '#4761 a fourth purpose allowed on the till boards, none rewritten: a board becomes a kiosk only by till_terminal_kiosk_set_v1',
  ),
  '1094_till_board_seat_display.sql': _NoOwnerRows(
    '#4473 new columns on the till boards, empty; their write is till_terminal_place_set_v1',
  ),
  '1089_till_board_price_tag.sql': _NoOwnerRows(
    '#4472 new columns on the till boards, a till by default and no item; their write is till_terminal_purpose_set_v1',
  ),
  '1074_studio_timetable.sql': _NoOwnerRows(
    '#3631 new tables and empty columns on the sessions; their writes are the timetable commands',
  ),
  '1112_class_room_not_a_seat.sql': _Fixture(
    'supabase/tests/database/714_class_room_not_a_seat.sql',
  ),
  '1105_session_room_is_a_place.sql': _Fixture(
    'supabase/tests/database/707_shared_room_guard.sql',
  ),
  '1184_practitioner_engagements.sql': _Fixture(
    'supabase/tests/database/765_practitioner_engagements.sql',
  ),
  '1197_client_records.sql': _Fixture(
    'supabase/tests/database/800_client_record_policy_upgrade.sql',
  ),
  '1157_session_resource_revisions.sql': _NoOwnerRows(
    '#4801 a revision on the rooms and practitioners, 1 on every row; it moves by its trigger, never from an owner value',
  ),
  '1248_order_payment_method.sql': _NoOwnerRows(
    'a new column on the customers, empty; its one write is set_customer_payment_method_v1, a method the owner chooses',
  ),
  // the sites' stored countries brought to the code they stand for
  '1246_country_values.sql': _Fixture(
    'supabase/tests/database/888_country_values.sql',
  ),
  '1095_session_copy_provenance.sql': _NoOwnerRows(
    '#3636 new columns on the timetable entries, empty; their write is session_entry_save when a week is copied',
  ),
  '1343_expense_category_vat.sql': _NoOwnerRows(
    '#5440 two optional columns on the expense categories, empty; their write is expense_category_save_v1',
  ),
};

/// The owed fixtures: lower it in the same commit that adds one.
const int _owedBudget = 8;

final _comment = RegExp(r'^\s*--.*$', multiLine: true);
final _shapeDdl = RegExp(
  r'\b(?:create table (?:if not exists )?public\.(\w+)\b|alter table (?:only )?(?:if exists )?public\.(\w+)\s+(?:add|drop|alter|rename)\b)',
  caseSensitive: false,
);
final _rowWrite = RegExp(
  r'\b(?:insert into public\.(\w+)\b[^;]*?\bselect\b|update public\.(\w+)\b)',
  caseSensitive: false,
);
final _upgradeBlock = RegExp(
  r'^-- BEGIN UPGRADE (\S+)\n(.*?)\n-- END UPGRADE$',
  multiLine: true,
  dotAll: true,
);

int _number(String name) => int.parse(name.substring(0, 4));

String _name(File f) => f.uri.pathSegments.last;

void main() {
  final tables = {for (final t in _masterTables.values) ...t};
  final migrations = {
    for (final f in sqlFiles('supabase/migrations'))
      _name(f): f.readAsStringSync(),
  };

  /// The migrations from [_floor] on that create or alter a master's table and write master rows.
  Set<String> detected() => {
    for (final e in migrations.entries)
      if (_number(e.key) >= _floor &&
          _changesShape(e.value.replaceAll(_comment, ''), tables))
        e.key,
  };

  test('every card of the Master data page names its tables', () {
    final kinds = {for (final k in MasterDataKind.values) k.name};
    expect(
      kinds.difference(_masterTables.keys.toSet()),
      isEmpty,
      reason: 'name the tables that hold its records in _masterTables',
    );
    expect(
      _masterTables.keys.toSet().difference(kinds).difference(_withoutCard),
      isEmpty,
      reason:
          'a master here that is no MasterDataKind is listed in _withoutCard',
    );
  });

  test('every migration that changes a master\'s shape and writes its rows is named with its proof', () {
    final unnamed = detected().difference(_shapeChanges.keys.toSet()).toList()
      ..sort();
    expect(
      unnamed,
      isEmpty,
      reason:
          'give each a kept upgrade fixture (rows in the old shape, the odd ones included, the upgrade, '
          'assertions that nothing an owner entered is lost) and name it in _shapeChanges',
    );
  });

  test('every migration named here exists, and one without a fixture still changes a master\'s shape', () {
    final found = detected();
    for (final e in _shapeChanges.entries) {
      expect(
        migrations.containsKey(e.key),
        isTrue,
        reason: '${e.key} is not in supabase/migrations',
      );
      if (e.value is! _Fixture) {
        expect(
          found,
          contains(e.key),
          reason:
              '${e.key} no longer reads as a shape change: take it out of _shapeChanges',
        );
      }
      switch (e.value) {
        case _NoOwnerRows(:final why):
          expect(
            why.trim(),
            isNotEmpty,
            reason: '${e.key}: say why no owner row is carried',
          );
        case _Owed(:final what):
          expect(
            what.trim(),
            isNotEmpty,
            reason: '${e.key}: say what the owed fixture carries',
          );
        case _Fixture():
          break;
      }
    }
  });

  test('a fixture runs its migration\'s own upgrade, verbatim', () {
    for (final e in _shapeChanges.entries) {
      final proof = e.value;
      if (proof is! _Fixture) continue;
      final file = File(proof.path);
      expect(
        file.existsSync(),
        isTrue,
        reason: '${proof.path} (fixture of ${e.key}) does not exist',
      );
      if (proof.path.startsWith('supabase/restore/')) {
        expect(
          File('scripts/upgrade_equivalence_check.sh').readAsStringSync(),
          contains(proof.path),
          reason:
              '${proof.path} is an archive seed the upgrade equivalence check does not stage',
        );
        continue;
      }
      final blocks = _upgradeBlock.allMatches(file.readAsStringSync()).toList();
      expect(
        blocks.where((b) => b.group(1) == e.key),
        isNotEmpty,
        reason: '${proof.path} holds no "-- BEGIN UPGRADE ${e.key}" block',
      );
      for (final b in blocks) {
        expect(
          b.group(1),
          e.key,
          reason:
              '${proof.path} replays ${b.group(1)}, not the migration it is named for',
        );
        expect(
          migrations[e.key]!.contains(b.group(2)!),
          isTrue,
          reason:
              'a block of ${proof.path} is not ${e.key}\'s text verbatim: copy it from the migration',
        );
      }
    }
  });

  test('every upgrade block of a database test is a fixture named here', () {
    final named = {
      for (final p in _shapeChanges.values)
        if (p is _Fixture) p.path,
    };
    final orphans = [
      for (final f in sqlFiles('supabase/tests/database'))
        if (_upgradeBlock.hasMatch(f.readAsStringSync()) &&
            !named.contains('supabase/tests/database/${_name(f)}'))
          _name(f),
    ];
    expect(
      orphans,
      isEmpty,
      reason: 'name each in _shapeChanges with the migration it replays',
    );
  });

  test('the owed fixtures only fall', () {
    final owed = _shapeChanges.values.whereType<_Owed>().length;
    expect(
      owed,
      lessThanOrEqualTo(_owedBudget),
      reason: 'a shape change is not owed: write its fixture',
    );
    expect(
      owed,
      greaterThanOrEqualTo(_owedBudget),
      reason:
          'a fixture was written: lower _owedBudget to $owed in the same commit',
    );
  });
}

bool _changesShape(String sql, Set<String> tables) {
  String? table(Match m) => m.group(1) ?? m.group(2);
  return _shapeDdl
          .allMatches(sql)
          .any((m) => tables.contains(table(m)!.toLowerCase())) &&
      _rowWrite
          .allMatches(sql)
          .any((m) => tables.contains(table(m)!.toLowerCase()));
}
