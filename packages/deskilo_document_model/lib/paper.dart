// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3852 - the sheet a document is printed on. Its wire words are the ones
// the analysis report already offers, 'A4' and 'Letter', and they are the
// same in a layout's `page` attribute, a business's setting and the value
// an invoice keeps from its issue.

/// A paper size, in millimetres. #4481: a till roll (80 or 58 mm wide) is one continuous page as long as what it carries;
/// its [heightMm] is only the height a layout's lengths in % resolve against.
enum Paper {
  a4('A4', 210, 297),
  letter('Letter', 215.9, 279.4),
  roll80('Roll80', 80, 297, roll: true),
  roll58('Roll58', 58, 297, roll: true);

  const Paper(this.wire, this.widthMm, this.heightMm, {this.roll = false});

  /// The word that names it on the wire and in a layout.
  final String wire;
  final double widthMm;
  final double heightMm;

  /// A roll: one page whose height follows its content, with no envelope window.
  final bool roll;

  /// The sheets a business, a country or a document kind chooses from; a till roll is a layout's paper, never one of them.
  static const List<Paper> sheets = [a4, letter];

  /// The till's rolls, the papers of a receipt and a day report.
  static const List<Paper> rolls = [roll80, roll58];

  /// The paper [wire] names, or null when it names none.
  static Paper? fromWire(String? wire) {
    for (final paper in values) {
      if (paper.wire == wire) return paper;
    }
    return null;
  }
}
