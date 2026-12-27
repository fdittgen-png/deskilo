// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:schedule_board/schedule_board.dart' show BoardLook;

import '../../../core/ui/kit/test_mark.dart';
import '../../../core/ui/me_kit/me_entry.dart';
import '../../../core/ui/me_kit/me_tokens.dart';
import '../domain/public_workspace.dart';
import 'place_look.dart';
import 'workspace_feedback.dart';

/// The workspaces of the map as cards to swipe through, under the map.
///
/// The card in front IS the selection: swiping moves the selection (and the
/// map glides to it), choosing a pin on the map brings its card to the
/// front. Tapping the card opens the workspace.
class DirectoryCarousel extends StatefulWidget {
  const DirectoryCarousel({
    super.key,
    required this.workspaces,
    required this.selected,
    required this.onSelect,
    required this.onOpen,
  });

  final List<PublicWorkspace> workspaces;
  final PublicWorkspace? selected;
  final ValueChanged<PublicWorkspace> onSelect;
  final ValueChanged<PublicWorkspace> onOpen;

  /// How many lines a name and an address have.
  static const int _lines = 2;

  /// How tall the cards are in the reader's letters: the lines of a name and of an address, and the room around them.
  static double heightOf(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return _lines * (BoardLook.lineOf(context, text.bodyLarge) + BoardLook.lineOf(context, text.bodySmall)) +
        MeSpace.s10;
  }

  @override
  State<DirectoryCarousel> createState() => _DirectoryCarouselState();
}

class _DirectoryCarouselState extends State<DirectoryCarousel> {
  late final PageController _pages = PageController(
    viewportFraction: 0.88,
    initialPage: _indexOf(widget.selected),
  );

  int _indexOf(PublicWorkspace? w) {
    if (w == null) return 0;
    final i = widget.workspaces
        .indexWhere((x) => x.id == w.id && x.source == w.source);
    return i < 0 ? 0 : i;
  }

  @override
  void didUpdateWidget(DirectoryCarousel old) {
    super.didUpdateWidget(old);
    final target = _indexOf(widget.selected);
    if (widget.selected != null &&
        _pages.hasClients &&
        (_pages.page?.round() ?? target) != target) {
      _pages.animateToPage(target,
          duration: const Duration(milliseconds: 320),
          curve: Curves.easeOutCubic);
    }
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.workspaces.isEmpty) return const SizedBox.shrink();
    final t = MeTokens.of(context);
    return SizedBox(
      height: DirectoryCarousel.heightOf(context),
      child: PageView.builder(
        key: const ValueKey('directory-carousel'),
        controller: _pages,
        itemCount: widget.workspaces.length,
        onPageChanged: (i) => widget.onSelect(widget.workspaces[i]),
        itemBuilder: (context, i) {
          final place = widget.workspaces[i], address = place.text('address');
          final id = '${place.source}/${place.id}';
          return Padding(
            padding: const EdgeInsets.fromLTRB(MeSpace.s1, MeSpace.s1, MeSpace.s1, MeSpace.s3),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: t.surface,
                borderRadius: MeRadius.cardAll,
                boxShadow: MeElevation.e3(t),
              ),
              child: Center(
                child: MeEntry(
                  key: ValueKey('directory-card-$id'),
                  title: place.name,
                  titleLines: DirectoryCarousel._lines,
                  hue: placeHueOf(context, place),
                  face: PlaceFace(place, keys: 'directory-card-picture-$id', size: MeLayout.faceSize),
                  corner: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: MeSpace.s1,
                    children: [if (place.isTest) const TestMark(), WorkspaceFeedback(workspace: place)],
                  ),
                  lines: [
                    if (address.isNotEmpty) Text(address, maxLines: DirectoryCarousel._lines, overflow: TextOverflow.ellipsis),
                  ],
                  onTap: () => widget.onOpen(place),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
