// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4992 -- one public place read from its address: the source it is published on and its id, never a key. The
// source's publishable key is found among the directory's known sources, so a link that names a place opens it in a
// fresh session. A place no longer listed, or a source the directory no longer names, is said as such, never as an
// empty card.
import '../domain/discovery_paging.dart';
import '../domain/public_workspace.dart';

/// What an address finds: the place as its source publishes it now; or, with no place, whether its source answered
/// that it no longer lists it ([sourceKnown]) or the directory names no such source any more.
class PlaceAtAddress {
  const PlaceAtAddress._(this.place, {required this.sourceKnown});

  final PublicWorkspace? place;
  final bool sourceKnown;

  /// The source answered and no longer lists the place.
  bool get notListed => place == null && sourceKnown;
}

/// How many pages of sources are read looking for the address's source: a bound, not a setting.
const int _maxSourcePages = 20;

/// Reads the place [id] published on [source], its key found among [discovery]'s sources. Throws [OtherSourcesUnread] for
/// a place of another installation while only the own one can be asked: such a place is not gone.
Future<PlaceAtAddress> readPlaceAtAddress(
  PublicDiscoveryRepository discovery,
  String source,
  String id,
) async {
  for (var page = 0; page < _maxSourcePages; page++) {
    final sources = await discovery.sources(page: page);
    for (final s in sources.sources) {
      if (s.origin != source) continue;
      final place = await discovery.detail(
        PublicWorkspace(id, s.origin, s.key, const {}),
      );
      return PlaceAtAddress._(place, sourceKnown: true);
    }
    if (sources.ownOnly) throw const OtherSourcesUnread();
    if (!sources.more) break;
  }
  return const PlaceAtAddress._(null, sourceKnown: false);
}
