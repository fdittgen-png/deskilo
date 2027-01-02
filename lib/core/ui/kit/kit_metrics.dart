// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3587 R1-a -- the dimensions of the shared kit, one place. Colours come from
// the ambient Theme (its ColorScheme), type from its text theme, never from
// here: the same part renders under the workspace and the personal theme.

/// The kit's dimensions.
abstract final class KitMetrics {
  /// The inside of a card.
  static const double cardPadding = 14;

  /// The leading tile of a row.
  static const double tile = 38;

  /// The smallest tap target.
  static const double minTarget = 48;

  /// The lines a help text may take under its field: as many as the longest one needs in the narrowest field. Without a
  /// number the platform cuts a help text at the end of its first line.
  static const int helpLines = 30;

  /// The gap between the parts of a row.
  static const double gap = 10;

  /// The space between a button's progress mark and its label.
  static const double buttonGap = 8;

  /// The widest a dropdown grows on a wide line (#3545).
  // content-fit: a dropdown never stretches past the length of its longest choice
  static const double dropdownMaxWidth = 240;

  /// #4795 -- the widest a paragraph is drawn inside a wider page (a hint, a notice, a sentence over a list): the page's
  /// own measure is its route's.
  // content-fit: a paragraph reads in lines of about eighty characters at the desk
  static const double paragraphMaxWidth = 720;

  /// The size of the progress mark inside a busy button.
  static const double progressMark = 18;

  /// The height of a split bar.
  static const double barHeight = 12;

  /// The narrowest a part of a split bar is drawn, so a small share shows.
  static const double barMinPart = 6;

  /// The widest a task opened at the desk grows (a centred dialog), so a form
  /// keeps its line length on a wide window (`showTaskSurface`, #3608).
  static const double taskDialogMaxWidth = 560;

  /// The width of a task beside the page at the desk; what stands at the foot of the page ends before it (a notice).
  static const double taskPanelWidth = 480;

  /// #3627 — the narrowest a door card is laid out on a desk grid.
  // content-fit: a door card holds its icon, a title of two or three words and its chevron
  static const double doorMinWidth = 240;

  /// The dot of a legend line.
  static const double dot = 12;

  /// #3628 — a list of choices beside the one shown at the desk (the roles
  /// of the space, the sections of a settings page).
  static const double choiceListWidth = 280;

  /// #4069 — how many of a list's next records a summary shows before its
  /// link to the rest ("All bookings (14)"): a member's next bookings.
  static const int previewRows = 3;

  // #4795 -- the insets and offsets that have no spacing step, one name per use.

  /// The thinnest room: above and below a badge's or a tag's words.
  static const double hairline = 1;

  /// Between the lines of a dense preview (a report's lines, a row's label).
  static const double nudge = 3;

  /// Beside the words of a small badge or tag, and between a toolbar's controls.
  static const double chipInset = 6;

  /// Beside the counter in a guide's bubble.
  static const double counterInset = 5;

  /// Between the hour cells of a week strip.
  static const double cellGap = 0.5;

  /// Beside a sheet's content where it has no form gutter of its own (the badge sign-in).
  static const double sheetSideInset = 20;

  /// Beside the words inside a text field (the theme's dense fields).
  static const double fieldInset = 14;

  /// Where a line under an icon row starts, so it lines up with the row's words.
  static const double iconTextIndent = 28;

  /// The room above an empty state at the top of a list.
  static const double emptyStateTop = 48;

  /// How far a report page's break line stays from the page's edges.
  static const double pageBreakInset = 48;

  /// Where a list row's words start after its leading tile.
  static const double listTextIndent = 72;

  /// Below the mark on the boot splash.
  static const double splashGap = 32;

  /// The room a small panel keeps while its content loads (the new member's defaults).
  static const double loadingSlotSmall = 80;

  /// The room a page's slot keeps while its content loads (a managed profile).
  static const double loadingSlot = 160;

  /// The room a sheet keeps while its content loads (a template, a process change).
  static const double loadingSlotSheet = 200;

  /// #4795 -- the least height a records table lays out its filter, a few rows and its footer in (at the reader's
  /// text size); shorter (a phone with its keyboard up), it scrolls as one at this height.
  static const double recordsFloor = 240;

  /// The least width of a column of words before the column goes instead, at the reader's text size.
  // content-fit: about sixteen characters, enough to tell one name from the next
  static const double recordTextLeast = 112;

  /// The most room one long text asks for beside the others of its table, at the reader's text size.
  // content-fit: about forty-five characters, a full business name
  static const double recordTextWhole = 320;

  /// What a figure's column keeps over the figure it was measured by, at the reader's text size.
  static const double recordFigureSlack = 2;
}
