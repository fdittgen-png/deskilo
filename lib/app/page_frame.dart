// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3604 (desk F3) — the one place a page is given its measure: the measure
// its route declares (route_classes.dart). The app's builder calls it for the
// window off the desk, the desk's page area for the room beside the
// navigation (desk_scaffold.dart). A route still on `framed` keeps today's
// frame (app_frame.dart: 960, canvas pages 1200); a route with its own
// measure is drawn in it, and no page file wraps itself.
import 'package:flutter/material.dart' show Colors, Theme;
import 'package:flutter/widgets.dart';

import '../core/ui/adaptive/page_measure.dart';
import '../core/ui/adaptive/task_surface.dart' show taskShown;
import '../core/ui/app_frame.dart';
import '../core/ui/open_modal.dart' show modalOpen;
import 'route_classes.dart';

/// [child], the page at [path], in its measure. [inside]: framing the desk's
/// page area rather than the window.
///
/// One widget for every measure, building one tree whatever the measure and
/// the room: only its numbers change. The window's navigator stands in this
/// frame, so a route of another measure, or a resize, never moves it in the
/// tree -- a moved navigator builds its pages again, and the page left
/// behind stays alive beside the new one (setup_member_path: /onboarding
/// twice after leaving Me).
Widget framePage(String path, Widget child, {required bool inside}) => _Framed(
  measure: measureOf(path),
  frameWidth: frameWidthFor(path),
  inside: inside,
  child: child,
);

class _Framed extends StatelessWidget {
  const _Framed({required this.measure, required this.frameWidth, required this.inside, required this.child});

  final PageMeasure measure;
  final double frameWidth;
  final bool inside;
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final media = MediaQuery.of(context);
      final room = box.maxWidth.isFinite ? box.maxWidth : media.size.width;
      final boxHeight = box.maxHeight.isFinite ? box.maxHeight : media.size.height;
      final f = _figures(media, room, boxHeight);
      final theme = Theme.of(context);
      // The framed column's backdrop; no colour paints nothing, in the same tree.
      // The window's navigator stands in the column, and with it the barrier of a dialog: the sides darken with it,
      // so that nothing beside the dialog looks usable. A task keeps its page readable and darkens nothing here.
      return ListenableBuilder(
        listenable: Listenable.merge([modalOpen, taskShown]),
        builder: (context, page) {
          final shaded = !inside && modalOpen.value && !taskShown.value && f.width < room;
          final plain = theme.scaffoldBackgroundColor;
          return DecoratedBox(
            key: const ValueKey('page-frame-sides'),
            decoration: BoxDecoration(
              color: shaded ? Color.alphaBlend(Colors.black54, plain) : (f.column ? plain : null),
            ),
            child: page,
          );
        },
        child: Center(
          child: SizedBox(
            width: f.width,
            height: box.maxHeight.isFinite ? box.maxHeight : null,
            child: DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: f.column
                  ? BoxDecoration(
                      border: Border.symmetric(vertical: BorderSide(color: theme.colorScheme.outlineVariant)),
                    )
                  : const BoxDecoration(),
              // Screens measure THIS column, not the window behind it.
              child: MediaQuery(data: f.media, child: child),
            ),
          ),
        ),
      );
    },
  );

  /// The column's width, what the page measures, and whether the framed
  /// column shows its edges.
  ({double width, MediaQueryData media, bool column}) _figures(MediaQueryData media, double room, double boxHeight) {
    switch (measure) {
      case PageMeasure.framed:
        // The window off the desk is measured by its media; the desk's page
        // area by the room it is given.
        final wide = inside ? room : media.size.width;
        final height = inside ? boxHeight : media.size.height;
        if (wide <= frameWidth) {
          return (width: room, media: inside ? media.copyWith(size: Size(room, boxHeight)) : media, column: false);
        }
        return (width: frameWidth, media: media.copyWith(size: Size(frameWidth, height)), column: true);
      case PageMeasure.shell:
        // #4795 slice 9 -- the page composes its own measure inside its own shell.
        return (width: room, media: media, column: false);
      case PageMeasure.reading || PageMeasure.form || PageMeasure.work:
        final (max, side) = switch (measure) {
          PageMeasure.reading => (kReadingColumnWidth, 0.0),
          PageMeasure.form => (kFormColumnWidth, 0.0),
          _ => (kWorkAreaMaxWidth, WorkArea.gutterFor(room)),
        };
        final width = (room - 2 * side).clamp(0.0, max);
        return (width: width, media: media.copyWith(size: Size(width, boxHeight)), column: false);
    }
  }
}
