// SPDX-License-Identifier: AGPL-3.0-or-later

/// The parts of a project's page. The open one stands in the page's address, so that a link opens the part it means.
enum ProjectTab {
  overview,
  work,

  /// Only while the business has the function "Milestones".
  milestones,
  team;

  /// The key of the part in the address.
  static const key = 'part';

  /// The part the address calls [word]; the overview for none and for a word nobody knows.
  static ProjectTab of(String? word) => values.asNameMap()[word] ?? overview;

  /// The word of the address for this part; null for the overview, which needs none.
  String? get word => this == overview ? null : name;

  /// What the address of a project ends with to open this part.
  String get query => this == overview ? '' : '?$key=$name';
}
