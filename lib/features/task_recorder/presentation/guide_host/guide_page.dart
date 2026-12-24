// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where a reader stands, compared with the page a step speaks about. The
// page of one record is known by its pattern alone; the id in the address
// on screen serves to stay on that record and goes nowhere else.
import 'package:deskilo_task_recording/action_catalogue.dart'
    show isPagePattern;
import 'package:go_router/go_router.dart';

import '../../domain/page_catalogue.dart';

/// Whether [here] is the page [page]: the same tab of Me, or the same
/// pattern, whichever record is open.
bool isOnGuidePage(GoRouterState here, String page) {
  final wanted = Uri.parse(page);
  if (wanted.path != '/me') return here.fullPath == page;
  // Me without a tab opens its first one.
  final open = {'tab': 'home', ...here.uri.queryParameters};
  return here.uri.path == '/me' &&
      {'tab': 'home', ...wanted.queryParameters}.entries.every(
        (part) => open[part.key] == part.value,
      );
}

/// Whether a control of [page] may be pointed at on [here]. Guides made
/// before pages of one record had a name call such a page by its list.
bool showsGuidePage(GoRouterState here, String page) =>
    isOnGuidePage(here, page) ||
    pageCatalogue.listOf(pageCatalogue.pageOf(here.fullPath) ?? '') == page;

/// Whether the reader has to open the record that a step on [page] means:
/// [page] shows one record and none of its kind is open there.
bool needsRecord(GoRouterState here, String page) =>
    isPagePattern(page) && !isOnGuidePage(here, page);

/// The address that brings the reader from [here] to [page], or null when
/// there is nothing to open. The open record is never left for a step that
/// speaks about it, and its other pages open for the same record; when no
/// record is open its list opens, and the reader chooses.
String? guideAddressOf(GoRouterState here, String page) {
  if (!isPagePattern(page)) {
    return here.uri.toString() == page ? null : page;
  }
  if (isOnGuidePage(here, page)) return null;
  final open = pageCatalogue.pageOf(here.fullPath) ?? '';
  final list = pageCatalogue.listOf(page);
  if (pageCatalogue.recordOf(open) == pageCatalogue.recordOf(page) &&
      pageCatalogue.listOf(open) == list) {
    final filled = page
        .split('/')
        .map(
          (part) => part.startsWith(':')
              ? here.pathParameters[part.substring(1)]
              : part,
        );
    if (!filled.contains(null)) {
      return filled.map((part) => Uri.encodeComponent(part!)).join('/');
    }
  }
  return here.uri.toString() == list ? null : list;
}
