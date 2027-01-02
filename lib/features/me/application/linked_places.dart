// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The person's places on the servers this device is linked to, narrowed as the rest of My places is. A server that did not
// answer stays among them whatever the page is narrowed to: what it holds is not known, and the page says so.
import '../../../core/text/collation.dart';
import '../domain/my_spaces.dart';
import '../domain/space_pairs.dart';
import 'personal_spaces_view.dart';

/// [servers] with the places [query] and [filter] let through; both sides of a business stay together. With [present] the places
/// the person has left are not among them.
List<LinkedServerSpaces> linkedPlaces(
  List<LinkedServerSpaces> servers, {
  String query = '',
  PersonalSpaceFilter filter = PersonalSpaceFilter.all,
  bool present = false,
}) {
  final needle = foldForSearch(query.trim());
  bool shown(LinkedSpace place) =>
      switch (filter) {
        PersonalSpaceFilter.all => true,
        PersonalSpaceFilter.active => place.standing == MySpaceStanding.member,
        PersonalSpaceFilter.requests => place.standing == MySpaceStanding.pending,
        PersonalSpaceFilter.history => place.standing == MySpaceStanding.left,
      } &&
      !(present && place.standing == MySpaceStanding.left) &&
      (needle.isEmpty || foldForSearch(place.name).contains(needle));
  return [
    for (final server in servers)
      if ([
            for (final sides in pairSides(server.spaces))
              if (sides.any(shown)) ...sides,
          ]
          case final places when places.isNotEmpty || server.unavailable)
        LinkedServerSpaces(
          source: server.source,
          key: server.key,
          spaces: places,
          unavailable: server.unavailable,
        ),
  ];
}
