// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4921 S7 -- Me › Discover: the directory's map and list, side by side where they fit, with a place opened in Me's
// peek rather than on a page of its own. The place's page is the directory's (PublicWorkspaceView, in the personal
// theme), so Ask to join and Write to the hosts are the same actions wherever a place is opened.
// #4921 S8 -- the peek has an address, `?peek=place:<id>`: opening a place writes it, Esc or a tap beside the peek
// takes it away again, and Back (the address without it) closes the peek.
// #4992 -- the address names the place by its source and id, `?peek=place:<source>/<id>`, so a link opened in a fresh
// app opens it too: the place is read from its address, and one its source no longer lists says so in the peek.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/backend/personal_home_providers.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/board/board_tools.dart';
import '../../../core/ui/lies_over.dart';
import '../../../core/ui/me_kit/me_peek.dart';
import '../../../core/ui/me_kit/me_says.dart';
import '../../directory/application/place_at_address.dart';
import '../../directory/domain/public_workspace.dart';
import '../../directory/presentation/directory_screen.dart';
import '../../directory/presentation/public_read_refusal.dart';
import '../../directory/presentation/public_workspace_view.dart';
import '../../directory/providers/directory_providers.dart';
import '../../sessions/presentation/class_directory_panel.dart';
import '../providers/me_calendar_providers.dart';

/// The places this session opened in the peek, by `<source>/<id>`: shown at once when the address names one again.
final _peekedPlacesProvider = Provider<Map<String, PublicWorkspace>>(
  (ref) => {},
);

class MeDiscover extends ConsumerStatefulWidget {
  const MeDiscover({
    super.key,
    this.focusSearch = false,
    this.initialKind,
    this.peek,
  });

  /// DirectoryScreen.focusSearch.
  final bool focusSearch;

  /// DirectoryScreen.initialKind.
  final String? initialKind;

  /// The address's peek (`place:<source>/<id>`); null or empty: none.
  final String? peek;

  /// The address's word for a place in the peek.
  static const String placePeek = 'place:';

  /// The address's parameter of the peek.
  static const String parameter = 'peek';

  @override
  ConsumerState<MeDiscover> createState() => _MeDiscoverState();
}

class _MeDiscoverState extends ConsumerState<MeDiscover> {
  /// The address of the peek shown, and where it was built: to close it when the address goes.
  String? _shown;
  BuildContext? _peekContext;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _follow());
  }

  @override
  void didUpdateWidget(MeDiscover old) {
    super.didUpdateWidget(old);
    if (old.peek != widget.peek) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _follow());
    }
  }

  /// Shows the peek the address names, or closes the one it no longer names.
  void _follow() {
    if (!mounted || widget.peek == _shown) return;
    final open = _peekContext;
    if (_shown != null) {
      _shown = null;
      _peekContext = null;
      // with what was opened from it; words typed there are asked about first
      if (open != null && open.mounted) closeOver(Navigator.of(open));
    }
    final peek = widget.peek;
    if (peek == null || !peek.startsWith(MeDiscover.placePeek)) return;
    final address = peek.substring(MeDiscover.placePeek.length);
    final place = ref.read(_peekedPlacesProvider)[address];
    if (place != null) {
      unawaited(
        _show(
          peek,
          PublicWorkspaceView(workspace: place, inPeek: true),
          place,
        ),
      );
      return;
    }
    // a source is an origin and has slashes of its own: the id is after the last one
    final at = address.lastIndexOf('/');
    if (at <= 0 || at == address.length - 1) return;
    unawaited(
      _show(
        peek,
        _PlaceAtAddress(
          source: address.substring(0, at),
          id: address.substring(at + 1),
        ),
        null,
      ),
    );
  }

  Future<void> _show(String peek, Widget body, PublicWorkspace? place) async {
    _shown = peek;
    await MePeek.show<void>(
      context,
      builder: (peekContext) {
        _peekContext = peekContext;
        return body;
      },
    );
    // closed here (Esc, beside it): the address lets go of it; closed by the address, it has already
    if (mounted && _shown == peek) {
      _shown = null;
      _peekContext = null;
      // closed because another page came below it: that page's address stays
      if (GoRouter.of(context).state.uri.path == GoRouterState.of(context).uri.path) _address(null);
    }
    if (mounted && place != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _refocus(place));
    }
  }

  /// The keyboard goes back to [place]'s View, as the person left it: the list may have built the place's row anew
  /// while the peek was open (a selected place), so the button is found again by its key.
  void _refocus(PublicWorkspace place) {
    if (!mounted) return;
    final key = ValueKey('directory-view-${place.source}/${place.id}');
    Element? button;
    void find(Element e) {
      if (button != null) return;
      if (e.widget.key == key) {
        button = e;
      } else {
        e.visitChildren(find);
      }
    }

    context.visitChildElements(find);
    // the button's own focus: the Focus nearest inside it
    Element? inside;
    void first(Element e) {
      if (inside != null) return;
      if (e.widget is Focus) {
        e.visitChildren((child) => inside ??= child);
      } else {
        e.visitChildren(first);
      }
    }

    button?.visitChildren(first);
    final at = inside;
    if (at != null) Focus.of(at, createDependency: false).requestFocus();
  }

  /// Goes to Discover's address with [peek] (null: none), keeping the rest of it.
  void _address(String? peek) {
    final uri = GoRouterState.of(context).uri;
    final query = {...uri.queryParameters}..remove(MeDiscover.parameter);
    if (peek != null) query[MeDiscover.parameter] = peek;
    context.go(
      Uri(
        path: uri.path,
        queryParameters: query.isEmpty ? null : query,
      ).toString(),
    );
  }

  void _open(PublicWorkspace place) {
    final address = '${place.source}/${place.id}';
    ref.read(_peekedPlacesProvider)[address] = place;
    final peek = '${MeDiscover.placePeek}$address';
    // the address still names it where the person left by another page while it was open
    widget.peek == peek ? _follow() : _address(peek);
  }

  /// The classes the person may book, in the peek; what they booked shows in their calendar after.
  Future<void> _classes() async {
    await MePeek.show<void>(
      context,
      builder: (_) => const ClassDirectoryPanel(),
    );
    if (mounted) ref.invalidate(meCalendarProvider);
  }

  @override
  Widget build(BuildContext context) => DirectoryScreen(
    focusSearch: widget.focusSearch,
    initialKind: widget.initialKind,
    onOpenPlace: (context, place) => _open(place),
    tools: [
      // #4921 S9 -- beside the places there are classes to book, and their directory opens in the peek, as a place does
      BoardTool.keyed(
        key: const ValueKey('me-discover-classes'),
        icon: Icons.self_improvement,
        label: context.l10n.sessionBookingTitle,
        place: BoardToolPlace.primary,
        onPressed: () => unawaited(_classes()),
      ),
    ],
  );
}

/// #4992 -- the place an address names, read from its source: the place's page; a notice when its source no longer
/// lists it (or the directory no longer names the source), never an empty card; a failed read with Try again.
class _PlaceAtAddress extends ConsumerWidget {
  const _PlaceAtAddress({required this.source, required this.id});

  final String source;
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final read = placeAtAddressProvider(source, id);
    return switch (ref.watch(read)) {
      AsyncValue(value: PlaceAtAddress(place: final place?)) =>
        PublicWorkspaceView(workspace: place, inPeek: true),
      AsyncValue(hasValue: true) => _sheet(
        context,
        MeNothing(
          key: const ValueKey('me-peek-place-gone'),
          icon: Icons.location_off_outlined,
          text: context.l10n.portalNoLongerPublished,
        ),
      ),
      AsyncValue(:final error?) => _sheet(
        context,
        Align(
          alignment: Alignment.topCenter,
          child: ReadFailureBanner(
            error: error,
            refusal: publicReadRefusal(context.l10n, error),
            // where the directory is, is asked again too
            onRetry: () => ref
              ..invalidate(directoryHomeProvider)
              ..invalidate(read),
            retryKey: const ValueKey('me-peek-place-retry'),
          ),
        ),
      ),
      _ => _sheet(context, const SizedBox.expand(), reading: true),
    };
  }

  /// While there is no place to show, the peek still says where it belongs and how it is put away.
  Widget _sheet(BuildContext context, Widget child, {bool reading = false}) =>
      MeSheet(title: context.l10n.meTabDiscover, fills: true, reading: reading, child: child);
}
