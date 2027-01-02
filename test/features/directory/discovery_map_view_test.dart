// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The map of Discover in a window that has no room for the list beside it (#2555, #5540).
//
// Invariants:
// - The places are cards to swipe through under the map, and the pin and the card in front are one selection: a swipe
//   selects the pin of the next place, a tap on a pin brings its card to the front. A tap on the card opens the place.
// - Every place shown has its pin in sight, and so have the credits of the map: nothing of it lies behind the cards.
// - A directory that did not answer is named over the map, with a way to ask again: there is no list here to say it in.
//   One that is never asked is not among them: the page says that.
// - Without a place to show there is neither a map nor a card: what the page has to say stands in their place.
// - A card has room for a long name and an address of two lines, and a pin for its name, also with larger letters.
import 'dart:convert';

import 'package:deskilo/features/directory/domain/discovery_paging.dart';
import 'package:deskilo/features/directory/domain/public_workspace.dart';
import 'package:deskilo/features/directory/presentation/directory_map.dart';
import 'package:deskilo/features/directory/presentation/directory_map_pins.dart';
import 'package:deskilo/features/directory/presentation/discovery_map_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/ui/me_kit/me_host.dart';
import '../../helpers/device_answers.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../ux/experience_guards.dart' show loadSheetFonts;

const _origin = 'https://host.example';

PublicWorkspace _place(String id, String name, double lat, double lng) => PublicWorkspace(id, _origin, 'key', {
  'name': name,
  'address': '9 quai des Pêcheurs\n34200 Sète',
  'latitude': '$lat',
  'longitude': '$lng',
});

final _nord = _place('nord', 'Atelier Nord', 50.63, 3.06);
final _mitte = _place('mitte', 'Halle Mitte', 46.78, 4.85);
final _sud = _place('sud', 'Studio Sud', 43.61, 3.88);

DiscoveryResults _found(List<PublicWorkspace> places) => DiscoveryResults(
  sources: [
    SourceListing(const DirectorySource(_origin, 'key'), cards: places, pages: 1, status: SourceStatus.ready),
  ],
);

class _BlankTiles extends TileProvider {
  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) => MemoryImage(
    base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAACklEQVR4nGMAAQAABQABDQottAAAAABJRU5ErkJggg==',
    ),
  );
}

/// The map and its cards as the page holds them: one selection for both.
class _Page extends StatefulWidget {
  const _Page(this.results, {this.onOpen, this.onRetry});

  final DiscoveryResults results;
  final ValueChanged<PublicWorkspace>? onOpen;
  final VoidCallback? onRetry;

  @override
  State<_Page> createState() => _PageState();
}

class _PageState extends State<_Page> {
  PublicWorkspace? _selected;

  void _select(PublicWorkspace place) => setState(() => _selected = place);

  @override
  Widget build(BuildContext context) {
    final places = widget.results.workspaces, selected = _selected;
    return Scaffold(
      body: DiscoveryMapView(
        map: DirectoryMap(
          workspaces: places,
          selected: selected == null ? null : '${selected.source}/${selected.id}',
          onSelect: _select,
          tileProvider: _BlankTiles(),
        ),
        results: widget.results,
        places: places,
        selected: selected,
        onSelect: _select,
        onOpen: widget.onOpen ?? (_) {},
        onRetry: widget.onRetry ?? () {},
        nothing: const Text('Nothing of it here'),
      ),
    );
  }
}

Future<void> _show(
  WidgetTester tester,
  DiscoveryResults results, {
  ValueChanged<PublicWorkspace>? onOpen,
  VoidCallback? onRetry,
  Size size = const Size(390, 800),
  double? textScale,
}) async {
  await pumpApp(
    tester,
    Theme(data: meTheme(), child: _Page(results, onOpen: onOpen, onRetry: onRetry)),
    overrides: standardTestOverrides(),
    size: size,
    textScale: textScale,
  );
  await _frames(tester);
}

/// Frames enough for a swipe and the camera, without waiting for the map to fall idle.
Future<void> _frames(WidgetTester tester) async {
  for (final wait in const [Duration.zero, Duration(seconds: 1)]) {
    await tester.pump(wait);
    await tester.pump(wait);
  }
}

Finder _card(PublicWorkspace place) => find.byKey(ValueKey('directory-card-${place.source}/${place.id}'));

DirectoryMapPin _pin(WidgetTester tester, PublicWorkspace place) =>
    tester.widget(find.byKey(ValueKey('directory-pin-${place.source}/${place.id}')));

/// The part of the pin of [place] that a finger meets.
Finder _pinTap(PublicWorkspace place) => find.byKey(ValueKey('directory-pin-${place.source}/${place.id}-tap'));

final _cards = find.byKey(const ValueKey('directory-carousel'));

/// Fails unless the card of [place] is the one in front: in the middle of the window.
void _expectInFront(WidgetTester tester, PublicWorkspace place) =>
    expect(tester.getCenter(_card(place)).dx, closeTo(tester.view.physicalSize.width / 2, 1), reason: place.name);

void main() {
  setUp(leaveTheFolderQuestionOpen);

  // the room of a card and of a pin is measured in the letters of the app: those of a test are twice as wide
  setUpAll(() => loadSheetFonts(always: true));

  testWidgets('a swipe selects the pin of the next place, and a tap on a pin brings its card to the front', (
    tester,
  ) async {
    await _show(tester, _found([_nord, _mitte, _sud]));
    _expectInFront(tester, _nord);

    await tester.fling(_cards, const Offset(-200, 0), 1000);
    await _frames(tester);
    _expectInFront(tester, _mitte);
    expect(_pin(tester, _mitte).selected, isTrue);

    // every place in sight again, and the first one chosen on the map
    await tester.tap(find.byKey(const ValueKey('directory-map-show-all')));
    await _frames(tester);
    await tester.tap(_pinTap(_nord));
    await _frames(tester);
    _expectInFront(tester, _nord);
    expect(_pin(tester, _nord).selected, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a tap on the card opens its place', (tester) async {
    final opened = <String>[];
    await _show(tester, _found([_nord, _sud]), onOpen: (place) => opened.add(place.id));
    await tester.tap(find.descendant(of: _card(_nord), matching: find.text('Atelier Nord')));
    expect(opened, ['nord']);
  });

  testWidgets('every place shown has its pin in sight, none behind the cards', (tester) async {
    await _show(tester, _found([_nord, _mitte, _sud]));
    final cards = tester.getRect(_cards), controls = tester.getRect(find.byKey(const ValueKey('directory-map-show-all')));
    for (final place in [_nord, _mitte, _sud]) {
      final pin = tester.getRect(_pinTap(place));
      expect(pin.bottom, lessThanOrEqualTo(cards.top), reason: place.name);
      expect(pin.right, lessThanOrEqualTo(controls.left), reason: '${place.name} beside the buttons of the map');
      expect(pin.top, greaterThanOrEqualTo(0), reason: place.name);
    }
  });

  testWidgets('a place chosen on the map comes to the middle of what the cards leave of it', (tester) async {
    await _show(tester, _found([_nord, _mitte, _sud]));
    await tester.tap(_pinTap(_mitte));
    await _frames(tester);
    final pin = tester.getRect(find.byKey(ValueKey('directory-pin-${_mitte.source}/${_mitte.id}')));
    expect(pin.bottomCenter.dy, closeTo(tester.getRect(_cards).top / 2, 1));
    expect(pin.bottomCenter.dx, closeTo(tester.view.physicalSize.width / 2, 1));
  });

  testWidgets('several places that stand close to each other come apart clear of the cards', (tester) async {
    final near = [_nord, _place('sued', 'Atelier am Hafen', 43.40, 3.70), _sud];
    await _show(tester, _found(near));
    expect(_pinTap(_sud), findsNothing, reason: 'two of them are one sign with their number');
    await tester.tap(find.byType(DirectoryClusterBubble));
    await _frames(tester);
    final cards = tester.getRect(_cards);
    for (final place in near.skip(1)) {
      expect(tester.getRect(_pinTap(place)).bottom, lessThanOrEqualTo(cards.top), reason: place.name);
    }
  });

  testWidgets('who the map is by can be read: the sign stands over the cards', (tester) async {
    await _show(tester, _found([_nord, _sud]));
    final sign = find.byTooltip('Credits of the map');
    expect(tester.getRect(sign).bottom, lessThanOrEqualTo(tester.getRect(_cards).top));
    await tester.tap(sign);
    await _frames(tester);
    expect(find.textContaining('OpenStreetMap contributors'), findsOneWidget);
  });

  testWidgets('a directory that did not answer is named over the map, and can be asked again', (tester) async {
    var asked = 0;
    await _show(
      tester,
      DiscoveryResults(
        sources: [
          ..._found([_nord]).sources,
          const SourceListing(DirectorySource('https://silent.example', 'key'), status: SourceStatus.failed),
        ],
        refused: const ['https://refused.example'],
      ),
      onRetry: () => asked++,
    );
    final notice = find.byKey(const ValueKey('directory-map-sources-failed'));
    expect(
      find.descendant(
        of: notice,
        matching: find.text('One directory did not answer. These results may be incomplete.\nhttps://silent.example'),
      ),
      findsOneWidget,
    );
    expect(find.textContaining('refused.example'), findsNothing);
    expect(tester.getRect(notice).bottom, lessThanOrEqualTo(tester.getRect(find.byType(DirectoryMap)).top));
    expect(_card(_nord), findsOneWidget, reason: 'what did answer is there');

    await tester.tap(find.byKey(const ValueKey('directory-map-sources-retry')));
    expect(asked, 1);
  });

  testWidgets('with every directory heard nothing is said over the map', (tester) async {
    await _show(tester, _found([_nord]));
    expect(find.byKey(const ValueKey('directory-map-sources-failed')), findsNothing);
  });

  testWidgets('without a place there is neither a map nor a card, and the page says what it has to say', (tester) async {
    await _show(tester, _found(const []));
    expect(_cards, findsNothing);
    expect(find.byType(DirectoryMap), findsNothing);
    expect(find.text('Nothing of it here'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final width in const [390.0, 320.0]) {
    testWidgets('at ${width.toInt()} a card has room for a long name and an address of two lines', (tester) async {
      final long = _place('long', 'Association des Artisans de Pézenas', 43.46, 3.42);
      await _show(tester, _found([long, _nord]), size: Size(width, 800));
      expect(tester.takeException(), isNull);
      final card = tester.getRect(_card(long));
      for (final words in ['Association des Artisans de Pézenas', '9 quai des Pêcheurs\n34200 Sète']) {
        final said = tester.getRect(find.descendant(of: _card(long), matching: find.text(words)));
        expect(card.expandToInclude(said), card, reason: words);
      }
    });
  }

  for (final scale in const [.85, 1.15, 1.3, 2.0]) {
    testWidgets('with letters $scale times as large the pins and the cards still have their room', (tester) async {
      final long = _place('long', 'Association des Artisans de la Ville de Pézenas et des Environs', 43.46, 3.42);
      await _show(tester, _found([_nord, long]), textScale: scale);
      expect(tester.takeException(), isNull);
      final cards = tester.getRect(_cards);
      for (final place in [_nord, long]) {
        expect(tester.getRect(_pinTap(place)).bottom, lessThanOrEqualTo(cards.top), reason: place.name);
      }
    });
  }
}
