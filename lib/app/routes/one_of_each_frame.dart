// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A frame with destinations (Me, the pages of a business) exists once: its pages keep their state in it. A link that opens
// such a page over another one can meet the frame again further down, as in My data, then a page of the business, then My
// data again. The router would then draw the same frame twice, which it cannot. The pages in between are closed instead and
// the page opens in the frame that is there, so the way back leads where that frame was opened from.
import 'package:go_router/go_router.dart';

/// [pages] with the page in front moved into its frame where that frame stands further down already. Whoever waits for one
/// of the pages closed for it is told that it closed.
RouteMatchList oneOfEachFrame(RouteMatchList pages) {
  final all = pages.matches;
  if (all.isEmpty || all.last is! ShellRouteMatch) return pages;
  final frame = all.last.route, front = pages.last;
  if (front is! ImperativeRouteMatch || !all.take(all.length - 1).any((page) => page.route == frame)) return pages;
  var below = pages.remove(front);
  while (below.matches.last.route != frame) {
    final between = below.last;
    below = below.remove(between);
    if (between is ImperativeRouteMatch && !between.completer.isCompleted) between.complete();
  }
  return below.push(front);
}
