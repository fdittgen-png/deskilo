// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml_events.dart';

import 'xlsx_table.dart';

/// The parts of a workbook, unpacked one by one when they are asked for and never past one limit for all of them.
class XlsxParts {
  XlsxParts._(this._headers, this._left);

  /// Opens the zip in [bytes], from which at most [limit] bytes may come out.
  factory XlsxParts.open(List<int> bytes, {required int limit}) {
    if (_begins(bytes, const [0xD0, 0xCF, 0x11, 0xE0])) {
      throw const XlsxReadException(XlsxReadProblem.oldOrLocked, 'a compound file, not a zip');
    }
    if (!_begins(bytes, const [0x50, 0x4B])) {
      throw const XlsxReadException(XlsxReadProblem.notAWorkbook, 'no zip');
    }
    final directory = ZipDirectory()..read(InputMemoryStream(bytes is Uint8List ? bytes : Uint8List.fromList(bytes)));
    if (directory.fileHeaders.isEmpty) {
      throw const XlsxReadException(XlsxReadProblem.damaged, 'a zip without its directory');
    }
    return XlsxParts._({for (final header in directory.fileHeaders) _key(header.filename): header}, limit);
  }

  final Map<String, ZipFileHeader> _headers;

  /// How many bytes may still come out; below zero once a part went past the limit.
  int _left;

  static bool _begins(List<int> bytes, List<int> mark) {
    if (bytes.length < mark.length) return false;
    for (final (i, byte) in mark.indexed) {
      if (bytes[i] != byte) return false;
    }
    return true;
  }

  /// One spelling per part: some writers put a slash in front, write it backwards, or change the case.
  static String _key(String path) {
    final name = path.replaceAll(r'\', '/').toLowerCase();
    return name.startsWith('/') ? name.substring(1) : name;
  }

  /// The part at [path] as text, or null when the workbook has none.
  String? text(String path) {
    final header = _headers[_key(path)];
    if (header == null) return null;
    final bytes = _unpack(header);
    if (_begins(bytes, const [0xFF, 0xFE]) || _begins(bytes, const [0xFE, 0xFF])) return _utf16(bytes);
    return utf8.decode(bytes);
  }

  /// The bytes of the part behind [header]. What came out counts also when the part is refused, so that a workbook of
  /// many parts that each go past the limit costs the limit once and not once for each of them.
  Uint8List _unpack(ZipFileHeader header) {
    if (_left < 0) throw const XlsxReadException(XlsxReadProblem.tooLarge, 'the limit was reached before this part');
    final file = header.file;
    final method = header.compressionMethod;
    final packed = method == ZipFile.zipCompressionStore || method == ZipFile.zipCompressionDeflate;
    if (file == null || !packed || header.generalPurposeBitFlag & 1 != 0) {
      throw const XlsxReadException(XlsxReadProblem.damaged, 'a part that is locked or packed in another way');
    }
    final raw = file.getRawContent();
    final out = _CountedOutput(_left);
    try {
      if (method == ZipFile.zipCompressionStore) {
        out.writeBytes(raw);
      } else {
        Inflate.stream(InputMemoryStream(raw), output: out);
      }
    } finally {
      _left -= out.written;
    }
    final bytes = out.getBytes();
    // An inflater stops without a word where its input ends: the checksum is what tells a whole part from half of one.
    if (getCrc32(bytes) != header.crc32) {
      throw const XlsxReadException(XlsxReadProblem.damaged, 'a part that does not match its checksum');
    }
    return bytes;
  }

  static String _utf16(Uint8List bytes) {
    final data = ByteData.sublistView(bytes);
    final endian = bytes[0] == 0xFF ? Endian.little : Endian.big;
    return String.fromCharCodes([for (var i = 2; i + 1 < bytes.length; i += 2) data.getUint16(i, endian)]);
  }
}

/// The output of an inflater that stops as soon as more than [limit] bytes came out.
class _CountedOutput extends OutputMemoryStream {
  _CountedOutput(this.limit);

  /// How many bytes may come out.
  final int limit;

  /// How many bytes came out, with the ones that went past the limit.
  int written = 0;

  void _count(int bytes) {
    written += bytes;
    if (written > limit) throw XlsxReadException(XlsxReadProblem.tooLarge, 'more than $limit bytes unpacked');
  }

  @override
  void writeByte(int value) {
    _count(1);
    super.writeByte(value);
  }

  @override
  void writeBytes(List<int> bytes, {int? length}) {
    _count(length ?? bytes.length);
    super.writeBytes(bytes, length: length);
  }

  @override
  void writeStream(InputStream stream) {
    _count(stream.length);
    super.writeStream(stream);
  }
}

/// The events of [xml], which must close every element it opens. Nothing outside the text is looked up: a document type
/// is passed over, and an entity it declares stays as it is written.
Iterable<XmlEvent> xlsxEvents(String xml) => parseEvents(xml, validateNesting: true);

/// The value of the attribute [name] of [element] whatever its prefix, or null.
String? xlsxAttribute(XmlStartElementEvent element, String name) {
  for (final attribute in element.attributes) {
    if (attribute.localName == name) return attribute.value;
  }
  return null;
}
