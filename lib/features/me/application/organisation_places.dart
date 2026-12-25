// SPDX-License-Identifier: AGPL-3.0-or-later
//
// My places by organisation: the houses of one organisation stand together under its name, the head first and then by
// country, before the person's own groups and in none of them; a house the person has asked to join stands last. A house keeps
// its organisation's order, whatever the person sorted or moved.
import '../../workspace/domain/organisation.dart';
import 'personal_spaces_view.dart';

/// The id of an organisation's group, under which the person's device remembers that they folded it.
String organisationGroupId(Organisation organisation) => 'organisation:${organisation.id}';

/// An organisation with those of its houses that are among the places shown.
typedef OrganisationPlaces = ({Organisation organisation, List<PersonalSpaceRow> houses});

/// [rows] apart: the houses of each of [organisations] that has one among them, and the places that belong to none.
/// [joinable] are the houses the person may ask to join, with those they have asked.
({List<OrganisationPlaces> organisations, List<PersonalSpaceRow> rest}) placesByOrganisation(
  List<PersonalSpaceRow> rows,
  List<Organisation> organisations, {
  List<JoinableHouse> joinable = const [],
}) {
  final rowOf = {
    for (final row in rows)
      for (final side in row.sides)
        if (side.ref.hostedHere) side.local?.id ?? side.ref.workspaceId: row,
  };
  // a business and its test side are two houses to the server and one place to the person
  final housed = <String>{};
  final groups = <OrganisationPlaces>[];
  for (final organisation in organisations) {
    final houses = [
      for (final id in [
        for (final house in organisation.byCountry) house.workspaceId,
        for (final house in joinable)
          if (house.asked && house.organisationId == organisation.id) house.workspaceId,
      ])
        if (rowOf[id] case final row? when housed.add(row.key)) row,
    ];
    if (houses.isNotEmpty) groups.add((organisation: organisation, houses: houses));
  }
  return (organisations: groups, rest: [for (final row in rows) if (!housed.contains(row.key)) row]);
}
