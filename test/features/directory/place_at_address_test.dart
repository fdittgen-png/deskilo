// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4992 -- a place read from its address (its source and id, no key): the key is the one the directory lists for
// that source; a place no longer listed and a source the directory no longer names are each said, never an empty card.
import 'package:deskilo/features/directory/application/place_at_address.dart';
import 'package:deskilo/features/directory/domain/discovery_paging.dart';
import 'package:deskilo/features/directory/domain/public_workspace.dart';
import 'package:flutter_test/flutter_test.dart';

class _Discovery implements PublicDiscoveryRepository {
  _Discovery(this.pages, this.published);

  /// The directory's pages of sources.
  final List<List<DirectorySource>> pages;

  /// source origin -> ids it publishes now.
  final Map<String, Set<String>> published;

  /// The keys the details were asked with.
  final List<String> askedWith = [];

  @override
  Future<DirectorySourcesPage> sources({int page = 0}) async =>
      DirectorySourcesPage(
        page < pages.length ? pages[page] : const [],
        more: page < pages.length - 1,
      );

  @override
  Future<SourceCardsPage> workspaces(
    DirectorySource source,
    String query, {
    int page = 0,
    String? kind,
    List<String> amenities = const [],
    List<String> accessibility = const [],
  }) => throw UnimplementedError();

  @override
  Future<PublicWorkspace?> detail(PublicWorkspace card) async {
    askedWith.add(card.key);
    return (published[card.source] ?? const {}).contains(card.id)
        ? PublicWorkspace(card.id, card.source, card.key, const {
            'name': 'Atelier',
          })
        : null;
  }
}

void main() {
  const home = DirectorySource('https://home.example', 'home-key');
  const far = DirectorySource('https://far.example', 'far-key');

  test('a place on a source of a later page is found, read with that source\'s key', () async {
    final discovery = _Discovery(
      [
        [home],
        [far],
      ],
      {
        'https://far.example': {'ws-9'},
      },
    );
    final found = await readPlaceAtAddress(
      discovery,
      'https://far.example',
      'ws-9',
    );
    expect(found.place?.id, 'ws-9');
    expect(discovery.askedWith, [
      'far-key',
    ], reason: 'the address carries no key; the directory\'s is used');
  });

  test('a place its source no longer lists says so', () async {
    final discovery = _Discovery(
      [
        [home],
      ],
      {'https://home.example': {}},
    );
    expect(
      await readPlaceAtAddress(discovery, 'https://home.example', 'ws-1'),
      predicate<PlaceAtAddress>((a) => a.notListed && a.place == null),
    );
  });

  test('a source the directory no longer names asks nobody', () async {
    final discovery = _Discovery([
      [home],
    ], const {});
    expect(
      await readPlaceAtAddress(discovery, 'https://gone.example', 'ws-1'),
      predicate<PlaceAtAddress>((a) => !a.sourceKnown && a.place == null),
    );
    expect(discovery.askedWith, isEmpty);
  });
}
