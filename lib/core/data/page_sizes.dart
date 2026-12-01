// SPDX-License-Identifier: AGPL-3.0-or-later

/// How many rows one paged read asks for: the server's own maximum page for that read, so a caller
/// that walks every page needs the fewest round trips and is never refused for asking too much.
/// test/lint/mirrored_bounds_test.dart compares each with the function that caps it.
abstract final class PageSizes {
  /// The largest page of the template search (search_workspace_templates, 0283).
  static const int templateSearchMax = 100;

  /// The largest page of a stock read (stock_page_reader, 0833).
  static const int stockPageMax = 200;
}
