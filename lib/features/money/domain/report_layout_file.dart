// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #875 — a positioned layout as a file that explains itself.
//
// The JSON band exchange (#864) made a design portable: export, let a
// person or Claude edit it, import it back, with the rules for editing
// travelling inside the file. This is the same promise for a layout,
// in XML. The how-to block is GENERATED from the constants the reader
// itself accepts, so the documentation can never list an element, a
// unit or a placeholder the engine would refuse.
import 'package:deskilo_document_model/layout_model.dart';
import 'package:deskilo_document_model/layout_units.dart';
import 'package:deskilo_document_model/layout_xml.dart';
import 'package:xml/xml.dart';

import 'invoice_pdf_template.dart';
import 'report_design_file.dart' show ReportDesignError, ReportDesignException;
import 'report_kind.dart';
import 'report_layout/layout_render.dart' show renderLayoutDocument;

/// The envelope around a `<report-layout>`.
abstract final class _ReportLayoutSchema {
  /// #880 — `<texts><text key="…">…</text></texts>`: the owner's texts
  /// of the exported language, beside the layout.
  static const String texts = 'texts';
  static const String text = 'text';
  static const String attrKey = 'key';

  static const String id = 'deskilo.report-layout';
  static const int version = 1;

  static const String root = 'deskilo-report-layout';
  static const String attrSchema = 'schema';
  static const String attrVersion = 'version';
  static const String attrKind = 'kind';
  static const String attrLanguage = 'language';
  static const String attrWorkspace = 'workspace';
  static const String attrExportedAt = 'exported-at';
}

/// What a file carries. The layout is its text exactly as it stands in the file: that is what the template stores and the
/// Liquid pass reads, and its loops and conditions are no XML a tree could keep.
class ReportLayoutFile {
  const ReportLayoutFile({
    required this.kindId,
    required this.language,
    required this.layoutXml,
    this.texts = const {},
  });

  final String kindId;

  /// '' for the base design, otherwise the language it overlays.
  final String language;
  final String layoutXml;

  /// #880 — the owner's texts of the exported language, so the file
  /// renders on its own and an import brings the wording along.
  final Map<String, String> texts;
}

/// The editing reference that travels with every export, as text for a
/// comment block. Built from the same constants `describe` prints.
String _layoutHowToEdit() => '''
HOW TO EDIT THIS FILE

Only the <report-layout> element and the optional <texts> element are
read on import; this comment and the envelope's attributes are
documentation regenerated on export. The layout is kept exactly as it
stands here, with its loops, conditions, comments and blank lines.

TEXTS — the owner's own wording (#880), reachable as {{ text.<key> }}:
  <texts><text key="greeting">Merci de votre confiance</text></texts>
  Edit the values here; an import replaces the same keys for the
  file's language. An unknown key prints nothing.

ZONES — children of <report-layout>, each fixed except the body:
  <header height="…">        top of page 1 only: the letterhead
  <continuation height="…">  top of pages 2+: a short strip naming the document
  <recipient window="fr|din|off" | x y w h/>
                             page-absolute; fr = 110 mm, din = 20 mm across,
                             45 mm down, inside an 85 x 40 mm aperture
  <body y="…">               the ONLY zone that flows and pages; y is where
                             it resumes (90mm under a window envelope)
  <footer height="…">        bottom of EVERY page

ELEMENTS — inside a zone, a <box> or a <column>:
  ${LayoutXml.content.map((t) => '<$t>').join(' ')}
  <text style="${LayoutStyle.values.map((v) => v.name).join('|')}" align="${LayoutAlign.values.map((v) => v.name).join('|')}" bold="true">…</text>
  <image name="library image" fit="${LayoutFit.values.map((v) => v.name).join('|')}" align="…"/>
  <table><col w="55%" align="right"/>… <row bold="true"><cell align="…">…</cell></row></table>
  <box>…</box>  <columns><column>…</column>…</columns>  <rule/>  <spacer size="4mm"/>
  <markup>a band in today's line markup, verbatim</markup>

FRAME — on any element: ${LayoutXml.frameAttributes.join(' ')}
  with x or y the element is placed ABSOLUTELY inside its parent;
  without, it FLOWS after its siblings. w and h apply to both.

UNITS: ${LengthUnit.values.map((u) => u == LengthUnit.percent ? '%' : u.name).join(' ')}
  a bare number is millimetres; px is the CSS pixel (1/96 inch);
  % is of the parent box — its width for x/w, its height for y/h.

LIQUID runs over the layout before it is read as XML:
  {{ field }}  {% if field != "" %}…{% endif %}  {% for line in lines %}…{% endfor %}
  values are XML-escaped for you; an absent field is empty, never nil.

PLACEHOLDERS: ${InvoicePdfTemplate.placeholders.join(', ')}
  lines iterate {label, qty, unit_price, net, vat_rate, amount, negative} and, on a traced goods line,
  {track_ids (one text), tracks (each {kind, code, quantity, expires_on, text})};
  vat iterates {rate, net, amount}.

RULES
  A file exported from one report cannot be imported into another: the
  kind must match. An import fills the layout twice, with sample data and
  with none, and refuses it with the place when it cannot be read: an
  element, attribute or unit outside this vocabulary, text outside every
  element, a second zone of the same name. A layout that fails when a
  document is printed falls back to its bands and is traced.
  Prove it before importing: dart run tool/report.dart check this-file.xml
''';

/// Where the layout stands in [content]: from the first `<report-layout` that is an element, not a word of a comment, to
/// the last `</report-layout>`. A layout without its end runs to the end of the envelope, so that one that was broken
/// off is refused as a layout, with its place. Null when no layout stands there.
({int start, int end})? _layoutSpan(String content) {
  final start = _layoutStart.allMatches(content).where((m) => m[0] == '<${LayoutXml.root}').firstOrNull?.start;
  if (start == null) return null;
  final end = _layoutEnd.allMatches(content).lastOrNull?.end;
  if (end != null && end > start) return (start: start, end: end);
  final envelope = content.lastIndexOf('</${_ReportLayoutSchema.root}');
  final rest = content.substring(start, envelope > start ? envelope : content.length);
  return (start: start, end: start + rest.trimRight().length);
}

/// The start of a layout, or a passage in which its name would be a word: a comment, a CDATA section, an instruction.
final RegExp _layoutStart = RegExp(
    '<!--[\\s\\S]*?-->|<!\\[CDATA\\[[\\s\\S]*?\\]\\]>|<\\?[\\s\\S]*?\\?>|<${LayoutXml.root}(?=[\\s/>])');
final RegExp _layoutEnd = RegExp('</${LayoutXml.root}\\s*>');

/// The layout inside [content], a file of [buildReportLayoutFile] or a layout by itself, exactly as it stands there; null
/// when there is none.
String? layoutTextOf(String content) {
  final span = _layoutSpan(content);
  return span == null ? null : content.substring(span.start, span.end);
}

/// Writes [layoutXml], the design of a document of [kind], into a file of its own, with the instructions for editing it
/// and the owner's [texts] of the [language]. The layout stands in it as it is stored and is not read: one that cannot be
/// read can still be exported and repaired.
String buildReportLayoutFile({
  required ReportKind kind,
  required String language,
  required String workspaceName,
  required String layoutXml,
  required DateTime exportedAt,
  Map<String, String> texts = const {},
}) {
  final b = XmlBuilder()
    ..processing('xml', 'version="1.0" encoding="UTF-8"');
  b.element(_ReportLayoutSchema.root, nest: () {
    b
      ..attribute(_ReportLayoutSchema.attrSchema, _ReportLayoutSchema.id)
      ..attribute(_ReportLayoutSchema.attrVersion, '${_ReportLayoutSchema.version}')
      ..attribute(_ReportLayoutSchema.attrKind, kind.id)
      ..attribute(_ReportLayoutSchema.attrLanguage, language)
      ..attribute(_ReportLayoutSchema.attrWorkspace, workspaceName)
      ..attribute(_ReportLayoutSchema.attrExportedAt,
        exportedAt.toUtc().toIso8601String())
      ..comment('\n${_layoutHowToEdit()}');
    if (texts.isNotEmpty) {
      b.element(_ReportLayoutSchema.texts, nest: () {
        for (final entry in texts.entries) {
          b.element(_ReportLayoutSchema.text, nest: () {
            b
              ..attribute(_ReportLayoutSchema.attrKey, entry.key)
              ..text(entry.value);
          });
        }
      });
    }
  });
  final envelope = b.buildDocument().toXmlString(pretty: true, indent: '  ');
  final end = envelope.lastIndexOf('</${_ReportLayoutSchema.root}');
  final layout = layoutTextOf(layoutXml) ?? layoutXml.trim();
  return '${envelope.substring(0, end)}$layout\n${envelope.substring(end)}\n';
}

/// The file [content] with an empty element in place of its layout at [span], so that where the layout stands is still
/// checked.
XmlDocument _envelopeOf(String content, ({int start, int end})? span) => XmlDocument.parse(
    span == null ? content : content.replaceRange(span.start, span.end, '<${LayoutXml.root}/>'));

/// Refuses text that stands in the file [content] beside its layout, for a check that reads the layout alone. A layout
/// without a file around it has none.
void refuseTextBesideLayout(String content) {
  final XmlDocument doc;
  try {
    doc = _envelopeOf(content, _layoutSpan(content));
  } on XmlException catch (e, st) {
    // trace-exempt: re-thrown as the refusal the check prints, with the parser's own error and stack in it.
    throw LayoutException(LayoutError.malformed, e.message, cause: e, stackTrace: st);
  }
  _refuseTextBeside(doc.rootElement);
}

/// Refuses text or a condition that stands straight in the envelope [root]: only the layout is stored, so an import would
/// lose it without a word.
void _refuseTextBeside(XmlElement root) {
  for (final node in root.children) {
    if (node is! XmlText && node is! XmlCDATA) continue;
    final text = layoutExcerpt(node.value ?? '');
    if (text.isNotEmpty) throw LayoutException(LayoutError.looseText, '${root.name.local}: $text');
  }
}

/// Reads a file back. What is wrong with the file itself is a [ReportDesignException], so the import speaks one language
/// for both formats; what is wrong with the layout inside is a [LayoutException] with its place.
///
/// The layout is taken out as text and never written anew. It is checked by filling it twice and reading it strictly:
/// with [sample], the full sample data in the reader's words, and with no data, because a condition may hide its fault
/// from either.
ReportLayoutFile parseReportLayoutFile(
  String content, {
  required Map<String, Object?> sample,
  ReportKind? expectedKind,
  int reminderLevels = 0,
}) {
  final span = _layoutSpan(content);
  final XmlDocument doc;
  try {
    doc = _envelopeOf(content, span);
  } on XmlException catch (e, st) {
    // trace-exempt: re-thrown as ReportDesignException with the
    // original stack attached — a malformed export is usually a tool's
    // fault, and the trace says which one.
    Error.throwWithStackTrace(
        ReportDesignException(ReportDesignError.malformed, e.message), st);
  }
  final root = doc.rootElement;
  if (root.name.local != _ReportLayoutSchema.root ||
      root.getAttribute(_ReportLayoutSchema.attrSchema) !=
          _ReportLayoutSchema.id) {
    throw ReportDesignException(
        ReportDesignError.notADesignFile, '<${root.name.local}>');
  }
  final version =
      int.tryParse(root.getAttribute(_ReportLayoutSchema.attrVersion) ?? '');
  if (version == null || version > _ReportLayoutSchema.version) {
    throw ReportDesignException(
        ReportDesignError.unsupportedVersion, 'version $version');
  }
  final kindId = root.getAttribute(_ReportLayoutSchema.attrKind) ?? '';
  final kind = reportKindById(kindId, reminderLevels: reminderLevels);
  if (kind == null) {
    throw ReportDesignException(ReportDesignError.unknownKind, kindId);
  }
  if (expectedKind != null && expectedKind.id != kind.id) {
    throw ReportDesignException(
        ReportDesignError.wrongKind, '${kind.id} into ${expectedKind.id}');
  }
  if (span == null || !root.childElements.any((e) => e.name.local == LayoutXml.root)) {
    throw ReportDesignException(
        ReportDesignError.invalidDesign, 'no <report-layout> inside');
  }
  _refuseTextBeside(root);
  final layoutXml = content.substring(span.start, span.end);
  final textsElement = root.childElements
      .where((e) => e.name.local == _ReportLayoutSchema.texts)
      .firstOrNull;
  final texts = {
    if (textsElement != null)
      for (final t in textsElement.childElements)
        if (t.name.local == _ReportLayoutSchema.text &&
            (t.getAttribute(_ReportLayoutSchema.attrKey) ?? '').isNotEmpty)
          t.getAttribute(_ReportLayoutSchema.attrKey)!: t.innerText,
  };
  for (final data in [withOwnerTexts(sample, texts), const <String, Object?>{}]) {
    renderLayoutDocument(layoutXml, data, strict: true);
  }
  return ReportLayoutFile(
    kindId: kind.id,
    language: root.getAttribute(_ReportLayoutSchema.attrLanguage) ?? '',
    layoutXml: layoutXml,
    texts: texts,
  );
}

/// The name of the file: the document, the language when it is not the base design, and the workspace.
String reportLayoutFileName({
  required String kindId,
  required String language,
  required String workspaceName,
}) {
  final slug = workspaceName
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-|-$'), '');
  return 'deskilo-report-layout-$kindId'
      '${language.isEmpty ? '' : '-$language'}'
      '${slug.isEmpty ? '' : '-$slug'}.xml';
}
