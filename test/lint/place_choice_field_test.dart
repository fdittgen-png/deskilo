// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One way to choose a place of the plan. A form that asks for a floor, a room, a table or a seat uses PlaceChoiceField (one
// or none) or PlacesChoiceField (several) of lib/core/ui/place_choice; a form with something of its own on each line, such as
// a price, uses PlaceTree of the same folder. They read the plan through planPlacesProvider, show it as a tree, search the
// whole path and say when the plan is being read, could not be read or is empty.
//
// What counts as a field of its own: a file that knows the floors, rooms, tables or seats (it reads the plan, runs through
// them, or holds one as a place) and builds a control to choose from (a dropdown, chips, options, ticks, a menu, a picker).
// What does not: a choice among the sites alone, which is a short flat list; a choice among the places of the stock, which
// are shelves; a tap on the drawn plan; the row of floors above a drawn plan (LevelChipRow), which turns its page.
//
// The lists name every file. A new form with the part is added to the first; a new field of its own is refused, and the
// second list only gets shorter. The third names what looks like such a field and is none.
import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';

/// The forms that choose a place with the shared part.
const _withThePart = {
  'lib/features/money/presentation/screens/till_board_purpose.dart',
  'lib/features/money/presentation/widgets/premises_lease_places.dart',
  'lib/features/money/presentation/widgets/purchase_place_field.dart',
  'lib/features/reservations/presentation/widgets/rent_out_place_field.dart',
  'lib/features/sessions/presentation/widgets/session_room_place_field.dart',
  'lib/features/stock/presentation/stock_place_stands_field.dart',
  'lib/features/workspace/presentation/widgets/cost_allocation_rule_form.dart',
};

/// The files that choose a place in another way, each with why the tree does not serve it.
const _ofItsOwn = {
  'lib/app/desk_calendar/desk_new_booking.dart':
      'the seats are the rows the board shows, already found there; the one drawn on is chosen',
  'lib/app/resource_agenda/resource_agenda_panel.dart':
      'it narrows a list to one place, or to a room of classes that is on no plan, and stores nothing',
  'lib/features/money/presentation/widgets/guest_pass_sale_section.dart':
      'the seats a pass can be sold for come from the server as one list, without the plan around them',
  'lib/features/plan/presentation/widgets/level_chip_row.dart':
      'it turns the page of a drawn plan and stores nothing',
  'lib/features/reservations/presentation/widgets/booking_controls.dart':
      'it changes the floor of the drawn plan one books on and stores nothing',
  'lib/features/workspace/presentation/widgets/member_note_composer/composer_reference_pickers.dart':
      'a note names a place like a booking or an invoice, with the one search all these links share',
};

/// The files the rule sees that choose something else.
const _noPlaceChosen = {
  'lib/app/desk_members/first_plan_field.dart': 'its levels are the levels of membership',
  'lib/features/editor/presentation/widgets/seat_properties_sheet.dart': 'what a seat has and which way it faces',
  'lib/features/money/presentation/screens/guest_passes_screen.dart': 'a pass for a day or for hours',
  'lib/features/money/presentation/widgets/premises_lease_fields.dart': 'the lessor; the places have the shared part',
  'lib/features/money/presentation/widgets/purchase_receipt_sheet.dart':
      'the category and the VAT rate; its place is PurchasePlaceField',
  'lib/features/stock/presentation/stock_place_editor.dart':
      'the kind, the use and the storage place around it; where it stands has the shared part',
  'lib/features/workspace/presentation/screens/sites_screen.dart': 'the site of each floor, among the sites alone',
  'lib/features/workspace/presentation/widgets/setting_place_sheet.dart': 'a place of the stock, a shelf',
};

/// A file that knows the floors, rooms, tables or seats.
final _knowsPlaces = RegExp(
  r'\b(levelsProvider|floorPlanProvider|rentablePlacesProvider|planPlacesProvider|rentOutPlacesProvider)\b'
  r'|\bin (\w+\.)?(levels|offices|desks|seats)\)'
  r'|\bList<(Level|Office|Desk|Seat|\w*Place)>'
  r'|\b(TillBoardPlace|PurchasePlace|RoomPlace|PlanPlace|PlaceRef)\b',
);

/// A control to choose from.
final _choosesFrom = RegExp(
  r'\b(\w*Dropdown\w*|AppChoice|RadioListTile|CheckboxListTile|SimpleDialogOption|PickedField|ChoiceChip|FilterChip'
  r'|PopupMenuItem|MenuItemButton|MenuChoice|showRefPicker|SearchAnchor|Autocomplete)(<[^(]*>)?\(',
);

/// The shared part, or its tree.
final _thePart = RegExp(r'\b(PlaceChoiceField|PlacesChoiceField|PlaceTree)\(');

/// Whether [source] builds a field of its own for a place.
bool _hasItsOwn(String source) => _knowsPlaces.hasMatch(source) && _choosesFrom.hasMatch(source);

/// [source] without its comment lines.
String _code(String source) =>
    [for (final line in source.split('\n')) if (!line.trimLeft().startsWith('//')) line].join('\n');

void main() {
  final sources = {
    for (final f in handWrittenDartFiles('lib'))
      if (!f.path.contains('lib/core/ui/place_choice/')) f.path.replaceAll('\\', '/'): _code(f.readAsStringSync()),
  };

  test('every form that chooses a place with the shared part is named', () {
    expect({for (final MapEntry(:key, :value) in sources.entries) if (_thePart.hasMatch(value)) key}, _withThePart);
  });

  test('no other file has a field of its own for a place', () {
    final own = {
      for (final MapEntry(:key, :value) in sources.entries)
        if (!_withThePart.contains(key) && _hasItsOwn(value)) key,
    };
    final named = {..._ofItsOwn.keys, ..._noPlaceChosen.keys};
    expect(own.difference(named), isEmpty,
        reason: 'use PlaceChoiceField or PlacesChoiceField of lib/core/ui/place_choice');
    expect(named.difference(own), isEmpty, reason: 'gone from here: take it off the list');
  });

  test('the rule sees the fields the forms had before the shared part', () {
    // a list of floors and rooms as a dropdown, one for a weight each, and chips
    expect(_hasItsOwn('DropdownButtonFormField<TillBoardPlace>(items: [])'), isTrue);
    expect(_hasItsOwn('ref.watch(levelsProvider); AppCompactDropdown<String>(value: id)'), isTrue);
    expect(_hasItsOwn('for (final o in plan.offices) ChoiceChip(label: o.name)'), isTrue);
    // the sites alone, and a list without a choice
    expect(_hasItsOwn('for (final s in sites) AppChoice(value: s.id)'), isFalse);
    expect(_hasItsOwn('for (final o in plan.offices) Text(o.name)'), isFalse);
  });
}
