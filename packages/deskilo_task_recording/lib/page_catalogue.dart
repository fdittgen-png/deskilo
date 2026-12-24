// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the guides ask the host about its pages. A page is named as the host's
// router registers it; the core never makes an address up.

/// The pages of the host a guide can stand on. The host answers from its own
/// list; an address that is not in it can never be written into a guide.
abstract interface class PageCatalogue {
  /// Whether a guide can stand on [page].
  bool holds(String page);

  /// [pattern], as the router matched it, when it names a page of the host.
  String? pageOf(String? pattern);

  /// The page a recorded opening of [target] led to: [payload] is what the
  /// recording kept with it, such as the tab of a page that is one route.
  String? pageOpened(String? target, Map<String, String> payload);

  /// The page the surface [id] is on; null for a surface of no page.
  String? pageOfSurface(String? id);

  /// The page the action [id] is done on, when its surface names one.
  String? pageOfAction(String? id);

  /// The page that can be opened for a step on [page] without knowing more:
  /// [page] itself, or the list to choose a record from. Null for the page of
  /// a record of which there is no list.
  String? entryOf(String page);
}
