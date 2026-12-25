// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:xml/xml_events.dart';

import 'xlsx_number.dart';
import 'xlsx_parts.dart';
import 'xlsx_table.dart';

/// Reads the first visible sheet of the workbook in [bytes], as Excel, LibreOffice, Numbers or Google Sheets save one.
///
/// It gives what a person sees in the sheet: texts, the stored results of formulas, numbers as decimal text (see
/// [XlsxCell.text]), each row under its own number. Hidden rows are rows. Dates stay the number they are. Nothing
/// outside the file is ever loaded. What cannot be read, or is more than [limits], is an [XlsxReadException].
XlsxTable readXlsx(List<int> bytes, {XlsxReadLimits limits = const XlsxReadLimits()}) {
  try {
    return _Workbook.open(XlsxParts.open(bytes, limit: limits.unpackedBytes)).firstSheet(limits);
  } on XlsxReadException {
    rethrow;
  } on Object catch (error, stack) {
    // The zip and XML packages and the decoding each fail in their own way on a broken file: all of them mean the same.
    Error.throwWithStackTrace(XlsxReadException(XlsxReadProblem.damaged, 'unreadable: ${error.runtimeType}'), stack);
  }
}

/// The refusal of a workbook that contradicts itself.
XlsxReadException _damaged(String detail) => XlsxReadException(XlsxReadProblem.damaged, detail);

/// A relationship of a part: the last word of its type, and its target inside the zip, or null for one outside.
typedef _Relation = ({String type, String? target});

/// The relationships in the part at [path] by their id; [folder] is where relative targets start. None without the part.
Map<String, _Relation> _relationsOf(XlsxParts parts, String path, String folder) {
  final relations = <String, _Relation>{};
  for (final event in xlsxEvents(parts.text(path) ?? '')) {
    if (event is! XmlStartElementEvent || event.localName != 'Relationship') continue;
    final target = xlsxAttribute(event, 'Target');
    final outside = xlsxAttribute(event, 'TargetMode')?.toLowerCase() == 'external';
    relations[xlsxAttribute(event, 'Id') ?? ''] = (
      type: (xlsxAttribute(event, 'Type') ?? '').split('/').last,
      target: target == null || outside ? null : _resolved(target, folder),
    );
  }
  return relations;
}

/// [target] as a path from the root of the zip: from [folder], unless it starts with a slash.
String _resolved(String target, String folder) {
  final path = <String>[];
  for (final step in [if (!target.startsWith('/')) ...folder.split('/'), ...target.split('/')]) {
    if (step == '..') {
      if (path.isNotEmpty) path.removeLast();
    } else if (step.isNotEmpty && step != '.') {
      path.add(step);
    }
  }
  return path.join('/');
}

/// The part that lists the sheets, and what it refers to.
class _Workbook {
  _Workbook._(this._parts, this._relations);

  /// Finds the workbook in [parts] and reads its list of sheets.
  factory _Workbook.open(XlsxParts parts) {
    final main = _relationsOf(parts, '_rels/.rels', '').values.where((r) => r.type == 'officeDocument').firstOrNull;
    final path = main?.target ?? 'xl/workbook.xml';
    final xml = path.toLowerCase().endsWith('.xml') ? parts.text(path) : null;
    if (xml == null) throw const XlsxReadException(XlsxReadProblem.notAWorkbook, 'a zip without a workbook');
    final cut = path.lastIndexOf('/') + 1;
    final folder = path.substring(0, cut);
    return _Workbook._(parts, _relationsOf(parts, '${folder}_rels/${path.substring(cut)}.rels', folder)).._read(xml);
  }

  final XlsxParts _parts;
  final Map<String, _Relation> _relations;

  /// The visible sheets in the order of their tabs: the name and the part, null where the zip has none.
  final _sheets = <(String, String?)>[];
  var _from1904 = false;

  void _read(String xml) {
    var root = true;
    for (final event in xlsxEvents(xml).whereType<XmlStartElementEvent>()) {
      final name = event.localName;
      if (root && name != 'workbook') {
        throw const XlsxReadException(XlsxReadProblem.notAWorkbook, 'an office file that is no workbook');
      }
      root = false;
      if (name == 'workbookPr') _from1904 = const {'1', 'true'}.contains(xlsxAttribute(event, 'date1904'));
      if (name != 'sheet' || (xlsxAttribute(event, 'state') ?? 'visible') != 'visible') continue;
      final relation = _relations[xlsxAttribute(event, 'id')];
      // A sheet that is one chart has no cells to read.
      if (relation != null && relation.type != 'worksheet') continue;
      _sheets.add((xlsxAttribute(event, 'name') ?? '', relation?.target));
    }
  }

  /// The first visible sheet, read within [limits].
  XlsxTable firstSheet(XlsxReadLimits limits) {
    if (_sheets.isEmpty) throw const XlsxReadException(XlsxReadProblem.notAWorkbook, 'no visible sheet with cells');
    final (name, path) = _sheets.first;
    final xml = path == null ? null : _parts.text(path);
    if (xml == null) throw _damaged('a sheet that is not in the file');
    final sheet = _Sheet(limits, strings: _strings(), formats: _formats(), from1904: _from1904)..read(xml);
    return XlsxTable(
      name: name,
      rows: sheet.rows,
      otherSheets: [for (final (name, path) in _sheets.skip(1)) if (_holdsSomething(path)) name],
    );
  }

  /// The part of the workbook of one [type], unpacked, or null.
  String? _partOf(String type) {
    final target = _relations.values.where((r) => r.type == type).firstOrNull?.target;
    return target == null ? null : _parts.text(target);
  }

  static final _content = RegExp(r'<(?:\w+:)?(?:v|t)(?:\s[^>]*)?>[^<]');

  /// Whether the sheet at [path] has a cell with content. One too large or too broken to tell counts as holding some:
  /// it is only named, and naming it is what keeps a person from missing it.
  bool _holdsSomething(String? path) {
    try {
      return path != null && _content.hasMatch(_parts.text(path) ?? '');
    } on Object {
      return true;
    }
  }

  /// The table of shared strings: each one text over all its runs.
  List<String> _strings() {
    final strings = <String>[];
    final text = StringBuffer();
    var inText = false;
    var hints = 0;
    for (final event in xlsxEvents(_partOf('sharedStrings') ?? '')) {
      switch (event) {
        case XmlStartElementEvent(localName: 'si', :final isSelfClosing):
          text.clear();
          if (isSelfClosing) strings.add('');
        case XmlStartElementEvent(localName: 'rPh', isSelfClosing: false):
          hints++;
        case XmlStartElementEvent(localName: 't', isSelfClosing: false):
          inText = hints == 0;
        case XmlTextEvent(:final value) || XmlCDATAEvent(:final value) when inText:
          text.write(value);
        case XmlEndElementEvent(localName: 't'):
          inText = false;
        case XmlEndElementEvent(localName: 'rPh'):
          hints--;
        case XmlEndElementEvent(localName: 'si'):
          strings.add(_unescaped('$text'));
      }
    }
    return strings;
  }

  /// The number format of each cell format, by its index.
  List<XlsxNumberFormat> _formats() {
    final codes = <int, String>{};
    final formats = <XlsxNumberFormat>[];
    // Conditional formats and the styles behind the cell formats use the same element names.
    String? list;
    for (final event in xlsxEvents(_partOf('styles') ?? '')) {
      if (event is XmlEndElementEvent && event.localName == list) list = null;
      if (event is! XmlStartElementEvent) continue;
      final name = event.localName;
      if (const {'numFmts', 'cellXfs'}.contains(name) && !event.isSelfClosing) list = name;
      final id = int.tryParse(xlsxAttribute(event, 'numFmtId') ?? '') ?? 0;
      if (list == 'numFmts' && name == 'numFmt') codes[id] = xlsxAttribute(event, 'formatCode') ?? '';
      if (list == 'cellXfs' && name == 'xf') formats.add(XlsxNumberFormat.of(id, codes[id]));
    }
    return formats;
  }
}

final _escaped = RegExp('_x([0-9A-Fa-f]{4})_');

/// [text] with the characters XML cannot hold, which a workbook writes as _x000A_.
String _unescaped(String text) =>
    text.contains('_x') ? text.replaceAllMapped(_escaped, (m) => String.fromCharCode(int.parse(m[1]!, radix: 16))) : text;

/// Reads the cells of one sheet, event by event.
class _Sheet {
  _Sheet(this.limits, {required this.strings, required this.formats, required this.from1904});

  final XlsxReadLimits limits;
  final List<String> strings;
  final List<XlsxNumberFormat> formats;
  final bool from1904;

  /// The rows with content so far.
  final rows = <XlsxRow>[];

  var _row = 0;
  var _cells = <int, XlsxCell>{};
  var _column = -1;

  // The cell being read: its type, its format, and what its elements said.
  String? _type;
  var _format = XlsxNumberFormat.plain;
  final _value = StringBuffer();
  var _hasValue = false;
  var _hasFormula = false;
  var _inText = false;
  var _hints = 0;

  /// Reads the part [xml] into [rows].
  void read(String xml) {
    var inData = false;
    for (final event in xlsxEvents(xml)) {
      if (event is XmlStartElementEvent) {
        if (event.localName == 'sheetData') inData = !event.isSelfClosing;
        if (inData) _start(event);
      } else if (event is XmlEndElementEvent) {
        if (event.localName == 'sheetData') inData = false;
        if (inData) _end(event.localName);
      } else if (_inText) {
        if (event is XmlTextEvent) _value.write(event.value);
        if (event is XmlCDATAEvent) _value.write(event.value);
      }
    }
  }

  void _start(XmlStartElementEvent event) {
    final open = !event.isSelfClosing;
    switch (event.localName) {
      case 'row':
        _row = _next(_row, xlsxAttribute(event, 'r'), int.tryParse);
        _cells = {};
        _column = -1;
      case 'c':
        _column = _next(_column, xlsxAttribute(event, 'r'), _columnOf);
        _type = xlsxAttribute(event, 't');
        final style = int.tryParse(xlsxAttribute(event, 's') ?? '') ?? 0;
        _format = style < formats.length ? formats[style] : XlsxNumberFormat.plain;
        _value.clear();
        _hasValue = _hasFormula = false;
      case 'f':
        _hasFormula = true;
      case 'v':
        _hasValue = true;
        _inText = open;
      case 't':
        _inText = open && _hints == 0;
      case 'rPh' when open:
        _hints++;
    }
  }

  void _end(String name) {
    switch (name) {
      case 'v' || 't':
        _inText = false;
      case 'rPh':
        _hints--;
      case 'c':
        _endCell();
      case 'row' when _cells.isNotEmpty:
        if (rows.length == limits.rows) {
          throw XlsxReadException(XlsxReadProblem.tooLarge, 'more than ${limits.rows} rows with content');
        }
        rows.add(XlsxRow(_row, _cells));
    }
  }

  /// The place [written] names, or the one after [before] when the writer left it out. Places rise: with one twice, or
  /// one before the last, nobody could say which of the two a person sees.
  int _next(int before, String? written, int? Function(String) read) {
    final place = written == null ? before + 1 : read(written);
    if (place == null || place <= before) throw _damaged('rows or cells out of order');
    return place;
  }

  /// The column of a cell reference, 0 for A1, or null.
  static int? _columnOf(String reference) {
    var column = 0;
    for (final unit in reference.toUpperCase().codeUnits) {
      if (unit < 0x41 || unit > 0x5A) break;
      column = column * 26 + unit - 0x40;
      if (column > 0xFFFF) return null;
    }
    return column == 0 ? null : column - 1;
  }

  void _endCell() {
    final cell = _cell('$_value');
    if (cell == null) return;
    if (_column >= limits.columns) {
      throw XlsxReadException(XlsxReadProblem.tooLarge, 'content past column ${limits.columns}');
    }
    _cells[_column] = cell;
  }

  /// The cell whose elements said [value], or null when it has no content.
  XlsxCell? _cell(String value) {
    if (_hasFormula && !_hasValue) return const XlsxCell('', kind: XlsxCellKind.unsolved);
    if (value.isEmpty) return null;
    switch (_type) {
      case 's':
        final index = int.tryParse(value.trim());
        if (index == null || index < 0 || index >= strings.length) throw _damaged('a shared string that is not there');
        return strings[index].isEmpty ? null : XlsxCell(strings[index]);
      case 'b':
        return XlsxCell(value.trim() == '1' ? 'true' : 'false');
      case 'e':
        return XlsxCell(value, kind: XlsxCellKind.error);
      case 'inlineStr' || 'str' || 'd':
        return XlsxCell(_unescaped(value));
      default:
        return _format.cell(value, from1904: from1904) ?? (throw _damaged('a number that is none'));
    }
  }
}
