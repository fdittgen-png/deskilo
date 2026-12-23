// PROTOTYPE (evidence, not for master): what a produced page draws, read back
// from the page itself, so a screen can show the very same thing.
import 'dart:convert';
import 'dart:math' as math;

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:vector_math/vector_math_64.dart' show Matrix4, Vector3;

/// Where a design element was drawn: once per page it reaches, once per turn of the loop it stands in.
class PlacedBox {
  PlacedBox(this.id, this.page, this.rect);
  final String id;
  final int page;
  final PdfRect rect; // points, from the bottom left of the page
}

final placed = Expando<List<PlacedBox>>();

/// Writes a mark around what [child] draws and notes the box it got.
class Marked extends pw.SingleChildWidget {
  Marked(this.id, pw.Widget child) : super(child: child);
  final String id;

  @override
  void paint(pw.Context context) {
    super.paint(context);
    (placed[context.document] ??= []).add(PlacedBox(id, context.pageNumber, context.localToGlobal(box!)));
    context.canvas.markContentBegin(PdfName('/$id'));
    paintChild(context);
    context.canvas.markContentEnd();
  }
}

/// One thing a page draws, in the order it is drawn.
sealed class Ink {
  Ink(this.at, this.element);
  final Matrix4 at; // page <- local
  final String? element; // the innermost design element around it
}

class InkText extends Ink {
  InkText(super.at, super.element, this.text, this.x, this.y, this.size, this.font, this.color, this.spacing, this.alpha);
  final String text, font;
  final double x, y, size, spacing, alpha;
  final PdfColor color;
  Vector3 get origin => at.transform3(Vector3(x, y, 0));
}

class InkRect extends Ink {
  InkRect(super.at, super.element, this.rect, this.fill, this.stroke, this.width);
  final PdfRect rect;
  final PdfColor? fill, stroke;
  final double width;
}

class InkImage extends Ink {
  InkImage(super.at, super.element, this.name);
  final String name;
}

class _State {
  _State(this.ctm);
  Matrix4 ctm;
  PdfColor fill = PdfColors.black, stroke = PdfColors.black;
  double width = 1, alpha = 1;
  _State copy() => _State(ctm.clone())..fill = fill..stroke = stroke..width = width..alpha = alpha;
}

final _token = RegExp(r'<([0-9a-fA-F]*)>|/([^\s\[\]<>/]+)|([-+]?\d*\.?\d+)|([A-Za-z*]+)|[\[\]]');

/// Reads the drawing operators the pdf package writes back into [Ink].
/// An operator it does not know is an error: a page that would be shown wrong must not be shown.
List<List<Ink>> pagePictures(PdfDocument document, {Set<String>? operators}) => [
  for (final page in document.pdfPageList.pages) _picture(page, operators),
];

List<Ink> _picture(PdfPage page, Set<String>? operators) {
  final out = <Ink>[];
  for (final content in page.contents) {
    final source = latin1.decode((content as dynamic).buf.output() as List<int>);
    var state = _State(Matrix4.identity());
    final saved = <_State>[];
    final marks = <String>[];
    final numbers = <double>[];
    final rects = <PdfRect>[];
    var name = '', hex = '', font = '';
    var size = 0.0, spacing = 0.0, x = 0.0, y = 0.0;
    void paint({bool fill = false, bool stroke = false}) {
      for (final r in rects) {
        out.add(InkRect(state.ctm.clone(), marks.lastOrNull, r, fill ? state.fill : null, stroke ? state.stroke : null, state.width));
      }
      rects.clear();
    }

    for (final m in _token.allMatches(source)) {
      if (m.group(1) != null) { hex = m.group(1)!; continue; }
      if (m.group(2) != null) { name = m.group(2)!; continue; }
      if (m.group(3) != null) { numbers.add(double.parse(m.group(3)!)); continue; }
      final op = m.group(4);
      if (op == null) continue;
      operators?.add(op);
      switch (op) {
        case 'q': saved.add(state.copy());
        case 'Q': if (saved.isNotEmpty) state = saved.removeLast();
        case 'cm':
          final n = numbers.sublist(numbers.length - 6);
          state.ctm = state.ctm.multiplied(Matrix4(n[0], n[1], 0, 0, n[2], n[3], 0, 0, 0, 0, 1, 0, n[4], n[5], 0, 1));
        case 'BMC': marks.add(name);
        case 'EMC': marks.removeLast();
        case 'rg': final n = numbers.sublist(numbers.length - 3); state.fill = PdfColor(n[0], n[1], n[2]);
        case 'RG': final n = numbers.sublist(numbers.length - 3); state.stroke = PdfColor(n[0], n[1], n[2]);
        case 'w': state.width = numbers.last;
        case 'gs': state.alpha = 0.5; // the one state the engine sets: the watermark's
        case 're': final n = numbers.sublist(numbers.length - 4); rects.add(PdfRect(n[0], n[1], n[2], n[3]));
        case 'm': rects.add(PdfRect(numbers[numbers.length - 2], numbers.last, 0, 0));
        case 'l':
          final from = rects.removeLast();
          rects.add(PdfRect.fromLTRB(from.left, from.bottom, numbers[numbers.length - 2], numbers.last));
        case 'f': paint(fill: true);
        case 'S' || 's': paint(stroke: true);
        case 'B' || 'b': paint(fill: true, stroke: true);
        case 'n' || 'h' || 'J' || 'j' || 'd' || 'M' || 'BT' || 'ET' || 'Tr' || 'W': if (op == 'n') rects.clear();
        case 'Tf': font = name; size = numbers.last; spacing = 0;
        case 'Tc': spacing = numbers.last;
        case 'Td': x = numbers[numbers.length - 2]; y = numbers.last;
        case 'TJ':
          final f = page.fonts['/$font']! as PdfTtfFont;
          final cmap = f.unicodeCMap.cmap;
          final text = String.fromCharCodes([for (var i = 0; i + 4 <= hex.length; i += 4) cmap[int.parse(hex.substring(i, i + 4), radix: 16)]]);
          out.add(InkText(state.ctm.clone(), marks.lastOrNull, text, x, y, size, f.fontName, state.fill, spacing, state.alpha));
        case 'Do': out.add(InkImage(state.ctm.clone(), marks.lastOrNull, name));
        default: throw StateError('the page draws with "$op", which the picture does not know');
      }
      numbers.clear();
    }
  }
  return out;
}

double mm(double pt) => pt * 25.4 / 72;
double topMm(PdfPage page, double y) => mm(page.pageFormat.height - y);
String inkAt(PdfPage page, Ink i) => i is InkText ? '${i.text}@${mm(i.origin.x).toStringAsFixed(2)},${topMm(page, i.origin.y).toStringAsFixed(2)}' : '$i';
double angleOf(Matrix4 m) => math.atan2(m.entry(1, 0), m.entry(0, 0));
