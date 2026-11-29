// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4523 (STK-17) -- the label formats an item or a group names: governed ids, not free text. Each format says its
// medium (an A4 sheet made as a PDF, or a thermal roll printed by ESC/POS), what it prints and its size. The server
// keeps the same ids (`public.label_formats`, migration 1008; `label_format_parity_test` holds the two together) and
// refuses any other. Pure: no l10n (the words of a format are the app's), no Flutter.

/// Where a format prints.
enum LabelMedium {
  /// An A4 sheet of labels, made as a PDF and sent to the system print or share.
  a4Sheet,

  /// A tag on the till's receipt printer (ESC/POS), one after the other on the roll.
  thermalRoll,
}

/// What a format prints of an item.
enum LabelField { name, price, unitPrice, barcode }

/// One label format.
class LabelFormat {
  const LabelFormat({
    required this.id,
    required this.medium,
    required this.widthMm,
    required this.heightMm,
    this.columns = 1,
    this.rows = 1,
    this.fields = LabelField.values,
  });

  /// The stable id stored in `label_template` and sent to the server.
  final String id;
  final LabelMedium medium;

  /// One label's size in millimetres; on a roll the width is the roll's, the height grows with what it prints (0).
  final double widthMm;
  final double heightMm;

  /// On a sheet: labels across and down one page.
  final int columns;
  final int rows;
  final List<LabelField> fields;

  /// Labels on one sheet.
  int get perPage => columns * rows;

  /// The narrowest roll this format prints on (millimetres); 0 for a sheet.
  int get minRollMm => medium == LabelMedium.thermalRoll ? widthMm.round() : 0;

  bool prints(LabelField field) => fields.contains(field);
}

/// The formats, in the order a picker offers them.
const labelFormats = <LabelFormat>[
  LabelFormat(id: 'shelf_a4_2x7', medium: LabelMedium.a4Sheet, widthMm: 90, heightMm: 38, columns: 2, rows: 7),
  LabelFormat(id: 'shelf_a4_3x8', medium: LabelMedium.a4Sheet, widthMm: 63.5, heightMm: 33.9, columns: 3, rows: 8),
  LabelFormat(id: 'tag_58', medium: LabelMedium.thermalRoll, widthMm: 58, heightMm: 0),
  LabelFormat(id: 'tag_80', medium: LabelMedium.thermalRoll, widthMm: 80, heightMm: 0),
];

/// The format named [id]; null for none or an id no format has.
LabelFormat? labelFormatOf(String? id) => labelFormats.where((f) => f.id == id).firstOrNull;

/// What this device can print on: whether a till printer is set, and its roll.
class LabelDevice {
  const LabelDevice({this.rollMm});

  /// The till printer's paper (58 or 80); null when no printer is set.
  final int? rollMm;
}

/// Whether [format] prints on [device]: a sheet always (the system print or share); a tag only on a printer whose
/// roll is at least as wide as the format.
bool _labelFormatFits(LabelFormat format, LabelDevice device) => switch (format.medium) {
  LabelMedium.a4Sheet => true,
  LabelMedium.thermalRoll => device.rollMm != null && device.rollMm! >= format.minRollMm,
};

/// The formats [device] can print, in the picker's order.
List<LabelFormat> labelFormatsFor(LabelDevice device) => [
  for (final f in labelFormats)
    if (_labelFormatFits(f, device)) f,
];
