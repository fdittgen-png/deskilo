// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One way from a place of the plan up to its floor and its site. A function of the server that has a seat, a table or a room and
// wants what is around it asks place_chain (kinds and ids) or place_path (with the site and the names), so that every
// function means the same floor and the same site.
//
// What counts: a function that takes the floor of a room itself (it reads the column level_id of offices to go on with it).
// Every way from a seat, a table or a room to the floor or the site passes there. What does not: a function that goes down,
// that is, compares the floor of a room with a floor it already has ("where o.level_id = p_level_id"); one that stops at the
// room; and a floor's own site, which takes no way.
//
// The list names every function that still goes by hand, each with why. It only gets shorter.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The one way itself.
const _theWay = 'place_chain';

/// The functions that take the floor of a room by hand, each with the reason.
const _byHand = {
  'analytics_seat_reopen': 'reads the seat with its blocked days in the same row',
  'assert_place_free': 'asks at every step up whether that place is booked, and stops at the first that is',
  'booking_place_hidden': 'runs for each booking a member reads; it stops where the booking already names the floor',
  'create_sample_data': 'reads all seats of the business in one read',
  'create_series': 'asks at each step whether the place is of the business and may be booked',
  'delete_plan_object': 'counts the bookings of all that hangs on a place in one read',
  'kpi_seat_capacity': 'reads all rooms of the business in one read',
  'mcp_place_v1': 'gives each step with its own columns to the assistant',
  'mcp_read_v1': 'reads all places of the business in one read',
  'place_visible_to': 'judges each step by its own hidden mark, for one person',
  'price_rule_quote': 'goes one step at a time and stops at the first place with a price',
  'public_availability_free_places': 'reads all seats of the business in one read',
  'reservation_hierarchy_guard': 'compares the booking with every other booking of the floor in one read',
  'reservation_place_visible': 'runs for each booking a member reads; it stops where the booking already names the floor',
  'reservation_rental_guard': 'stops where the booking already names the floor, then looks for a rental of any step',
  'room_rentals_v1': 'reads all rented rooms of the business in one read',
  'room_visible': 'judges the room and its floor by their own hidden marks, for each room of a list',
  'set_level_kind_v1': 'finds the bookings and the rentals of a floor in one read',
  'setup_goal_place_free': 'reads all seats of the business in one read',
  'till_terminal_seat_v1': 'takes the room and the floor of a seat, a table and a room in turn, with the words of each',
};

/// The text of a function without its comments.
String _bare(String sql) => sql.replaceAll(RegExp('--[^\n]*'), '');

/// Whether [sql] takes the floor of a room itself, as the head of this file says.
bool goesByHand(String sql) {
  final text = _bare(sql);
  final names = {
    for (final m in RegExp(r'\boffices\s+(?:as\s+)?(\w+)', caseSensitive: false).allMatches(text)) m[1]!,
  };
  final compared = RegExp(r'\b(on|where|and|or|when|if)\s*\(?\s*$', caseSensitive: false);
  for (final name in names) {
    for (final m in RegExp('(?<![\\w.])${RegExp.escape(name)}\\.level_id\\b').allMatches(text)) {
      final goesDown = compared.hasMatch(text.substring(0, m.start)) && RegExp(r'^\s*=').hasMatch(text.substring(m.end));
      if (!goesDown) return true;
    }
  }
  return false;
}

void main() {
  test('no other function goes from a place up to its floor by hand, and the list only gets shorter', () {
    final found = {
      for (final f in Directory('supabase/schema/functions').listSync().whereType<File>())
        if (f.path.endsWith('.sql') && goesByHand(f.readAsStringSync())) f.uri.pathSegments.last.replaceFirst('.sql', ''),
    }..remove(_theWay);
    expect(
      found.difference(_byHand.keys.toSet()),
      isEmpty,
      reason: 'take the floor and the site from place_chain or place_path; the list of this test takes no new function',
    );
    expect(_byHand.keys.toSet().difference(found), isEmpty, reason: 'these do not go by hand any more: take them off the list');
  });

  test('the way up is found in each of its forms, and a way down is none', () {
    for (final up in [
      'select lv.site_id from public.offices o join public.levels lv on lv.id = o.level_id',
      'select o.level_id into v_level from public.offices o where o.id = v_office;',
      'v := coalesce(p_level, (select x.level_id from public.offices as x where x.id = p_office));',
    ]) {
      expect(goesByHand(up), isTrue, reason: up);
    }
    for (final other in [
      'select o.id from public.levels l join public.offices o on o.level_id = l.id',
      'select 1 from public.offices o where (o.level_id = p_level_id)',
      'select c.id from public.place_chain(p_kind, p_id) c -- offices o, o.level_id',
      'select r.level_id from public.reservations r',
    ]) {
      expect(goesByHand(other), isFalse, reason: other);
    }
  });
}
