// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4368 (CS6) -- the bytes of a till receipt for an ESC/POS receipt printer. A pure encoder: a [ReceiptPrint] (words and
// amounts already formatted by the caller, in the reader's language) and an [EscposProfile] (paper width, code page)
// in, the bytes a printer on raw TCP takes out. It decides nothing about the sale: a copy repeats the document and is
// marked as one, it never repeats a payment. No dependency: the commands are a handful of bytes.
import 'dart:typed_data';

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show LineTrack;

/// The code page the printer is told to use (ESC t n) and the table that turns text into its bytes.
enum EscposCodePage {
  /// PC437 (the printer's usual default): é ß ñ à, no euro sign.
  cp437(0, _cp437),

  /// PC858: the Western European page with the euro sign.
  cp858(19, _cp858);

  const EscposCodePage(this.select, this._upper);

  /// The `n` of `ESC t n` that selects this page on an Epson-compatible printer.
  final int select;
  final String _upper;

  /// The byte of [rune] in this page, or null when the page has no such character.
  int? byteOf(int rune) {
    if (rune < 0x80) return rune;
    final at = _upper.runes.toList().indexOf(rune);
    return at < 0 ? null : 0x80 + at;
  }
}

/// #4436 -- a line's track IDs as the roll prints them: `LOT-7 ×3, LOT-9 ×1`; a page without the × sign (PC437)
/// prints `LOT-7 x3`, never a question mark.
String _tracksText(List<LineTrack> tracks, EscposCodePage page) {
  final text = tracks.map((t) => t.text).join(', ');
  return page.byteOf(0xD7) == null ? text.replaceAll('×', 'x') : text;
}

// The upper halves (0x80-0xFF) of the two pages, one character per byte.
const _cp437 = 'ÇüéâäàåçêëèïîìÄÅÉæÆôöòûùÿÖÜ¢£¥₧ƒáíóúñÑªº¿⌐¬½¼¡«»░▒▓│┤╡╢╖╕╣║╗╝╜╛┐└┴┬├─┼╞╟╚╔╩╦╠═╬╧╨╤╥╙╘╒╓╫╪┘┌█▄▌▐▀αßΓπΣσµτΦΘΩδ∞φε∩≡±≥≤⌠⌡÷≈°∙·√ⁿ²■ ';
const _cp858 = 'ÇüéâäàåçêëèïîìÄÅÉæÆôöòûùÿÖÜø£Ø×ƒáíóúñÑªº¿®¬½¼¡«»░▒▓│┤ÁÂÀ©╣║╗╝¢¥┐└┴┬├─┼ãÃ╚╔╩╦╠═╬¤ðÐÊËÈ€ÍÎÏ┘┌█▄¦Ì▀ÓßÔÒõÕµþÞÚÛÙýÝ¯´­±‗¾¶§÷¸°¨·¹³²■ ';

/// What the printer is set up as: the paper (58 or 80 mm) and the code page.
class EscposProfile {
  const EscposProfile({this.paperMm = 80, this.codePage = EscposCodePage.cp858, this.cutAfter = true});

  final int paperMm;
  final EscposCodePage codePage;

  /// Whether the receipt ends with a cut (a printer without a cutter ignores it, but a tear-off one need not get it).
  final bool cutAfter;

  /// The characters one line holds in the printer's normal font: 48 on 80 mm paper, 32 on 58 mm.
  int get columns => paperMm >= 80 ? 48 : 32;
}

/// One line of the receipt: its words, the quantity when it is not one, and its amount.
class ReceiptPrintLine {
  const ReceiptPrintLine({required this.label, required this.amount, this.detail = '', this.tracks = const []});

  final String label;
  final String amount;

  /// A second, indented line under the label (for instance `0.35 kg`); empty when there is none.
  final String detail;

  /// #4436 -- the track IDs this goods line took, as the receipt froze them (`LOT-7 ×3`, a piece's tag); none for a
  /// line that took nothing traced, so an untraced receipt prints as before.
  final List<LineTrack> tracks;
}

/// A tender as the receipt says it: its words and its amount.
class ReceiptPrintTender {
  const ReceiptPrintTender({required this.label, required this.amount});

  final String label;
  final String amount;
}

/// The receipt as it is printed, every word and amount already in the reader's language and currency.
class ReceiptPrint {
  const ReceiptPrint({
    required this.business,
    required this.title,
    required this.issuedAt,
    required this.lines,
    required this.totalLabel,
    required this.total,
    required this.taxLabel,
    required this.tax,
    required this.tenders,
    this.taxSplit = const [],
    this.changeLabel = '',
    this.change = '',
    this.copyMark = '',
    this.footer = '',
    this.qr = '',
    this.note = '',
    this.customer = '',
    this.seller = '',
    this.fiscal = const [],
  });

  final String business;

  /// For instance `Receipt R-00001`.
  final String title;
  final String issuedAt;
  final List<ReceiptPrintLine> lines;
  final String totalLabel;
  final String total;
  final String taxLabel;
  final String tax;

  /// #4373 -- the tax by VAT rate under [tax], each a label and its amount; empty for a receipt that states only the total.
  final List<({String label, String amount})> taxSplit;
  final List<ReceiptPrintTender> tenders;
  final String changeLabel;
  final String change;

  /// The word that marks a reprint (`COPY`); empty on the original. A copy prints the same document under it.
  final String copyMark;
  final String footer;

  /// #4583 -- the customer's note the sale was made with, printed under the payment; empty for none.
  final String note;

  /// #4583 -- the customer the sale was made to, with its word (`Customer: Ada Lovelace`), printed under the date; empty
  /// for a sale to nobody named.
  final String customer;

  /// #4873 -- who made the sale, with its word (`Served by: Ana`), printed under the customer; empty where unknown.
  final String seller;

  /// What the QR code carries (for instance the address that shows the receipt); empty for none.
  final String qr;

  /// #4369 -- what the fiscal record of the sale prints under the payment (a German TSE's values, or its outage), each a
  /// line as the TSE returned it; empty where none is printed.
  final List<String> fiscal;
}

const _esc = 0x1B;
const _gs = 0x1D;
const _lf = 0x0A;

/// The bytes of [receipt] for a printer set up as [profile].
Uint8List encodeReceipt(ReceiptPrint receipt, EscposProfile profile) {
  final out = _Bytes(profile);
  final cols = profile.columns;
  out
    ..raw([_esc, 0x40]) // initialise
    ..raw([_esc, 0x74, profile.codePage.select])
    ..align(1);
  if (receipt.copyMark.isNotEmpty) out.line(receipt.copyMark, bold: true, double: true);
  out
    ..line(receipt.business, bold: true)
    ..line(receipt.title)
    ..line(receipt.issuedAt);
  if (receipt.customer.isNotEmpty) out.line(receipt.customer);
  if (receipt.seller.isNotEmpty) out.line(receipt.seller);
  out
    ..align(0)
    ..line('-' * cols);
  for (final l in receipt.lines) {
    out.pair(l.label, l.amount, cols);
    if (l.detail.isNotEmpty) out.line('  ${l.detail}');
    if (l.tracks.isNotEmpty) out.line('  ${_tracksText(l.tracks, profile.codePage)}');
  }
  out.line('-' * cols);
  if (receipt.taxLabel.isNotEmpty) out.pair(receipt.taxLabel, receipt.tax, cols);
  for (final t in receipt.taxSplit) {
    out.pair('  ${t.label}', t.amount, cols);
  }
  out.pair(receipt.totalLabel, receipt.total, cols, bold: true, double: true);
  for (final t in receipt.tenders) {
    out.pair(t.label, t.amount, cols);
  }
  if (receipt.change.isNotEmpty) out.pair(receipt.changeLabel, receipt.change, cols);
  if (receipt.note.isNotEmpty) out.line('\n${receipt.note}');
  if (receipt.fiscal.isNotEmpty) out.line('');
  for (final f in receipt.fiscal) {
    out.line(f);
  }
  if (receipt.footer.isNotEmpty || receipt.qr.isNotEmpty) out.align(1);
  if (receipt.footer.isNotEmpty) out.line('\n${receipt.footer}');
  if (receipt.qr.isNotEmpty) out.qr(receipt.qr);
  out.feed(profile.cutAfter ? 3 : 4);
  if (profile.cutAfter) out.raw([_gs, 0x56, 0x42, 0x03]); // feed and partial cut
  return out.take();
}

/// #4523 -- a price tag of an item, as it prints on the roll: its name, its price large, the price per stock unit and
/// its barcode; every word and amount already formatted by the caller.
class TagPrint {
  const TagPrint({required this.name, this.price = '', this.unitPrice = '', this.text = '', this.barcode = '', this.ean13 = false});

  final String name;
  final String price;
  final String unitPrice;

  /// A code no barcode holds, printed as it is; empty for none.
  final String text;

  /// What the barcode carries; empty for none.
  final String barcode;

  /// Whether [barcode] is the 13 digits of an EAN-13 (else it prints as Code 128).
  final bool ean13;
}

/// The bytes of [tags] one after the other for a printer set up as [profile], each ending with a cut.
Uint8List encodeTags(List<TagPrint> tags, EscposProfile profile) {
  final out = _Bytes(profile)
    ..raw([_esc, 0x40])
    ..raw([_esc, 0x74, profile.codePage.select]);
  for (final t in tags) {
    out
      ..align(1)
      ..line(t.name, bold: true);
    if (t.price.isNotEmpty) out.line(t.price, bold: true, double: true);
    if (t.unitPrice.isNotEmpty) out.line(t.unitPrice);
    if (t.text.isNotEmpty) out.line(t.text);
    if (t.barcode.isNotEmpty) out.barcode(t.barcode, ean13: t.ean13);
    out.feed(profile.cutAfter ? 3 : 4);
    if (profile.cutAfter) out.raw([_gs, 0x56, 0x42, 0x03]);
  }
  return out.take();
}

/// The drawer-kick command (`ESC p`): pin 2 (0) or pin 5 (1), a pulse of [onMs] then [offMs] (2 ms units on the wire).
Uint8List drawerKick({int pin = 0, int onMs = 50, int offMs = 500}) =>
    Uint8List.fromList([_esc, 0x70, pin.clamp(0, 1), (onMs ~/ 2).clamp(0, 255), (offMs ~/ 2).clamp(0, 255)]);

class _Bytes {
  _Bytes(this.profile);

  final EscposProfile profile;
  final _b = BytesBuilder();

  void raw(List<int> bytes) => _b.add(bytes);

  void align(int n) => raw([_esc, 0x61, n]);

  void feed(int n) => raw([_esc, 0x64, n]);

  Uint8List take() => _b.toBytes();

  /// The bytes of [s] as printed text: a control character is a space, never a command to the printer.
  List<int> text(String s) {
    final out = <int>[];
    for (final r in s.runes) {
      out.add(r < 0x20 || r == 0x7F ? 0x20 : profile.codePage.byteOf(_plain(r)) ?? 0x3F);
    }
    return out;
  }

  /// Typographic marks the pages lack, as their plain neighbours.
  int _plain(int r) => switch (r) {
    0x2018 || 0x2019 => 0x27,
    0x201C || 0x201D => 0x22,
    0x2013 || 0x2014 => 0x2D,
    0x00A0 || 0x202F => 0x20,
    _ => r,
  };

  void _style({bool bold = false, bool double = false}) {
    raw([_esc, 0x45, if (bold) 1 else 0]);
    raw([_gs, 0x21, if (double) 0x11 else 0]);
  }

  void line(String s, {bool bold = false, bool double = false}) {
    _style(bold: bold, double: double);
    for (final part in s.split('\n')) {
      raw(text(part));
      raw([_lf]);
    }
    if (bold || double) _style();
  }

  /// [left] and [right] on one line, the right one flush right; a left that does not fit wraps on the lines above.
  /// In double width a character takes two columns.
  void pair(String left, String right, int cols, {bool bold = false, bool double = false}) {
    final width = double ? cols ~/ 2 : cols;
    final room = width - right.runes.length - 1;
    final parts = _wrap(left, room < 4 ? width : room);
    _style(bold: bold, double: double);
    for (var i = 0; i < parts.length; i++) {
      final last = i == parts.length - 1;
      var row = parts[i];
      if (last) {
        final pad = width - row.runes.length - right.runes.length;
        row = '$row${' ' * (pad < 1 ? 1 : pad)}$right';
      }
      raw(text(row));
      raw([_lf]);
    }
    if (bold || double) _style();
  }

  List<String> _wrap(String s, int width) {
    final out = <String>[];
    var rest = s.runes.toList();
    if (rest.isEmpty) return [''];
    while (rest.length > width) {
      var cut = width;
      final space = rest.sublist(0, width + 1).lastIndexOf(0x20);
      if (space > 0) cut = space;
      out.add(String.fromCharCodes(rest.sublist(0, cut)).trimRight());
      rest = rest.sublist(cut).skipWhile((c) => c == 0x20).toList();
    }
    out.add(String.fromCharCodes(rest));
    return out;
  }

  /// A native barcode (`GS k`), its digits printed beneath: EAN-13 of 13 digits, else Code 128 (code set B) of [data].
  void barcode(String data, {required bool ean13}) {
    raw([_gs, 0x68, 60]); // height in dots
    raw([_gs, 0x77, if (profile.paperMm >= 80) 3 else 2]); // module width
    raw([_gs, 0x48, 0x02]); // the text below
    if (ean13) {
      final body = text(data);
      raw([_gs, 0x6B, 0x43, body.length, ...body]);
    } else {
      // a brace starts a command of the printer and is written twice to print itself
      final body = [0x7B, 0x42, ...text(data.replaceAll('{', '{{'))];
      raw([_gs, 0x6B, 0x49, body.length, ...body]);
    }
    raw([_lf]);
  }

  /// A native QR code: model 2, module size 4, error correction M (the printer draws it).
  void qr(String data) {
    final body = text(data);
    final n = body.length + 3;
    raw([_gs, 0x28, 0x6B, 0x04, 0x00, 0x31, 0x41, 0x32, 0x00]); // model 2
    raw([_gs, 0x28, 0x6B, 0x03, 0x00, 0x31, 0x43, 0x04]); // module size
    raw([_gs, 0x28, 0x6B, 0x03, 0x00, 0x31, 0x45, 0x31]); // error correction M
    raw([_gs, 0x28, 0x6B, n & 0xFF, n >> 8, 0x31, 0x50, 0x30, ...body]); // store
    raw([_gs, 0x28, 0x6B, 0x03, 0x00, 0x31, 0x51, 0x30]); // print
    raw([_lf]);
  }
}
