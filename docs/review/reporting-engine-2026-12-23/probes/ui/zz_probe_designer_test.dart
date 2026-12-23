// Probe (evidence, not for master): the report editor driven through the real page.
import 'dart:convert';
import 'dart:typed_data';

import 'package:deskilo/core/share/file_sharer.dart';
import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:deskilo/features/money/domain/report_design_file.dart';
import 'package:deskilo/features/money/domain/report_kind.dart';
import 'package:deskilo/features/money/domain/report_layout_file.dart';
import 'package:deskilo/features/money/presentation/widgets/report_visual_editor.dart' show ReportVisualLine;
import 'package:file_selector/file_selector.dart' show XFile;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pdf_text.dart';
import '../../helpers/real_async.dart';
import '../../helpers/screens/invoices.dart' show pumpInvoices, seededMoney;
import '../../helpers/screens/report_designer.dart' show openEditor;

const _invoice = ReportKind(id: 'invoice', slot: ReportRootSlot());
void report(String id, String what, Object? measured) => debugPrint('PROBE $id | $what | $measured');

Future<void> tapKey(WidgetTester tester, String key) async {
  final f = find.byKey(ValueKey(key));
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Future<void> tapText(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text));
  await tester.pumpAndSettle();
  await tester.tap(find.text(text));
  await tester.pumpAndSettle();
}

Finder band(String name) => find.descendant(
    of: find.byKey(ValueKey('invoice-template-$name')), matching: find.byType(TextField), matchRoot: true);

Future<void> write(WidgetTester tester, Map<String, String> bands) async {
  await tapText(tester, 'Markup');
  for (final e in bands.entries) {
    await tester.ensureVisible(band(e.key));
    await tester.enterText(band(e.key), e.value);
    await tester.pumpAndSettle();
  }
  await tapText(tester, 'Visual');
}

Future<Map<String, String>> read(WidgetTester tester) async {
  await tapText(tester, 'Markup');
  final out = {for (final b in ['header', 'body', 'footer']) b: tester.widget<TextField>(band(b)).controller!.text};
  await tapText(tester, 'Visual');
  return out;
}

Future<Object?> drag(WidgetTester tester, String from, String onto) async {
  final a = find.byKey(ValueKey(from)), b = find.byKey(ValueKey(onto));
  await tester.ensureVisible(a);
  await tester.pumpAndSettle();
  final gesture = await tester.startGesture(tester.getCenter(a));
  await tester.pump(const Duration(milliseconds: 700));
  await gesture.moveTo(tester.getCenter(b));
  await tester.pump();
  await gesture.up();
  await tester.pumpAndSettle();
  return tester.takeException();
}

bool canLeave(WidgetTester tester) => tester
    .widgetList<PopScope>(find.ancestor(of: find.byKey(const ValueKey('invoice-template-save')), matching: find.byWidgetPredicate((w) => w is PopScope)))
    .first.canPop;

String layoutFile(String inner, {String language = ''}) => buildReportLayoutFile(kind: _invoice, language: language, workspaceName: 'W',
    layoutXml: '<report-layout><body>$inner</body></report-layout>', exportedAt: DateTime.utc(2026));

XFile file(String text, String name) => XFile.fromData(Uint8List.fromList(utf8.encode(text)), name: name);

void main() {
  testWidgets('D1 a line dragged into another band', (tester) async {
    await pumpInvoices(tester, money: await seededMoney());
    await openEditor(tester);
    await write(tester, {'header': 'H0\nH1\nH2', 'body': 'B0\nB1\nB2'});
    final error = await drag(tester, 'visual-header-line-0', 'visual-body-drop-2');
    report('D1', 'H0 dropped on B2', '${jsonEncode(await read(tester))} error: ${error.toString().split('\n').first}');
    await write(tester, {'header': 'H0\nH1\nH2\nH3', 'body': 'B0'});
    final error2 = await drag(tester, 'visual-header-line-3', 'visual-body-drop-0');
    report('D1', 'H3 dropped on the only line of the body', '${jsonEncode(await read(tester))} error: ${error2.toString().split('\n').first}');
  }, skip: const bool.fromEnvironment('NEW'));

  testWidgets('D2 a line dragged to the end, and a loop line on its own', (tester) async {
    await pumpInvoices(tester, money: await seededMoney());
    await openEditor(tester);
    await write(tester, {'header': 'H0\nH1\nH2', 'body': ''});
    await drag(tester, 'visual-header-line-0', 'visual-header-drop-2');
    report('D2', 'H0 dropped on the last line: the lowest place a drag reaches', jsonEncode((await read(tester))['header']));
    report('D2', 'drop places in an empty band', find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('visual-body-drop')).evaluate().length);
    await write(tester, {'header': '', 'body': '{% for l in lines %}\n{{ l.label }} | {{ l.amount }}\n{% endfor %}'});
    await drag(tester, 'visual-body-line-2', 'visual-body-drop-0');
    report('D2', 'the end of a loop dragged above its start', jsonEncode((await read(tester))['body']));
  }, skip: const bool.fromEnvironment('NEW'));

  testWidgets('D3 import and removal of a layout, and the way out', (tester) async {
    final money = await seededMoney();
    money.pdfTemplate = const InvoicePdfTemplate(header: 'STORED', layouts: {'invoice': '<report-layout><body><text>OLD</text></body></report-layout>'});
    await pumpInvoices(tester, money: money, picker: (_) async => file(layoutFile('<text>NEW</text>'), 'l.xml'));
    await openEditor(tester);
    report('D3', 'can leave without being asked, before', canLeave(tester));
    await tapKey(tester, 'report-layout-import');
    report('D3', 'after importing over a stored layout: asked first / can leave without being asked',
        '${find.byKey(const ValueKey('report-designer-replace-confirm')).evaluate().isNotEmpty} / ${canLeave(tester)}');
    await tapKey(tester, 'report-layout-remove');
    report('D3', 'after removing the layout: asked first / can leave without being asked', '${find.byType(AlertDialog).evaluate().isNotEmpty} / ${canLeave(tester)}');
  }, skip: const bool.fromEnvironment('NEW'));

  testWidgets('D4 export without a layout of its own', (tester) async {
    var saved = 0;
    await pumpInvoices(tester, money: await seededMoney(), saver: ({required bytes, required fileName}) async { saved++; return fileName; });
    await openEditor(tester);
    await tapKey(tester, 'report-layout-export');
    report('D4', 'files saved / notices shown', '$saved / ${find.byType(SnackBar).evaluate().length}');
  }, skip: const bool.fromEnvironment('NEW'));

  testWidgets('D5 the PDF button', (tester) async {
    final money = await seededMoney();
    money.pdfTemplate = const InvoicePdfTemplate(
      header: 'BANDSHEAD {{ text.greeting }}', body: 'BANDSBODY', texts: {'greeting': 'OWNERSGREETING'},
      layouts: {'invoice': '<report-layout><body><text>LAYOUTONLY</text></body></report-layout>'});
    Uint8List? made;
    await pumpInvoices(tester, money: money, sharer: ({required bytes, required fileName, required mimeType, text}) async { made = bytes; return FileShareOutcome.values.first; });
    await openEditor(tester);
    await tapKey(tester, 'invoice-template-quick-preview');
    report('D5', 'the quick preview says: layout / bands', '${find.textContaining('LAYOUTONLY', findRichText: true).evaluate().length} / ${find.descendant(of: find.byKey(const ValueKey('report-quick-preview')), matching: find.textContaining('BANDSBODY', findRichText: true)).evaluate().length}');
    await tapKey(tester, 'report-preview-directory-close');
    await tapKey(tester, 'invoice-template-pdf');
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('invoice-template-share')));
    });
    await untilRealAndPumped(tester, () => made != null, what: 'the shared PDF');
    final text = pdfPageLines(made!).join(' ');
    report('D5', 'the PDF says: layout / bands / the owner\'s text', '${text.contains('LAYOUTONLY')} / ${text.contains('BANDSBODY')} / ${text.contains('OWNERSGREETING')}');
  });

  testWidgets('D6 the continuation in the design file', (tester) async {
    final money = await seededMoney();
    money.pdfTemplate = const InvoicePdfTemplate(header: 'H', body: 'B', footer: 'F', continuation: 'STOREDSTRIP');
    List<int>? saved;
    await pumpInvoices(tester, money: money,
      saver: ({required bytes, required fileName}) async { saved = bytes; return fileName; },
      picker: (_) async => file(buildReportDesignFile(kind: _invoice, language: 'fr', workspaceName: 'W',
          bands: const ReportBands(header: 'NH', body: 'NB', footer: 'NF', continuation: 'NEWSTRIP'), exportedAt: DateTime.utc(2026)), 'd.json'));
    await openEditor(tester);
    await tapKey(tester, 'report-design-export');
    final json = jsonDecode(utf8.decode(saved!)) as Map<String, dynamic>;
    report('D6', 'the exported file carries the stored strip', jsonEncode(json).contains('STOREDSTRIP'));
    await tapKey(tester, 'report-design-import');
    if (find.byKey(const ValueKey('report-designer-replace-confirm')).evaluate().isNotEmpty) await tapKey(tester, 'report-designer-replace-confirm');
    await tapKey(tester, 'invoice-template-save');
    report('D6', 'a French design imported with a new strip, then saved: default header / default strip / French overlay',
        '${money.pdfTemplate.header} / ${money.pdfTemplate.continuation} / ${money.pdfTemplate.translations.keys.toList()}');
    report('D6', 'the editor after Save is still open', find.byKey(const ValueKey('report-editor-page')).evaluate().isNotEmpty);
  }, skip: const bool.fromEnvironment('NEW'));

  testWidgets('D9 an undesigned invoice in the designer, and the first element added', (tester) async {
    final money = await seededMoney();
    await pumpInvoices(tester, money: money);
    await openEditor(tester);
    report('D9', 'the designer of an invoice nobody designed shows', '"Empty band" ${find.textContaining('Empty band').evaluate().length} times');
    await write(tester, {'header': 'Thank you'});
    await tapKey(tester, 'invoice-template-save');
    report('D9', 'stored after adding one line', 'header "${money.pdfTemplate.header}", body "${money.pdfTemplate.body}", footer "${money.pdfTemplate.footer}"');
  });

  testWidgets('D10 the page count', (tester) async {
    await pumpInvoices(tester, money: await seededMoney());
    await openEditor(tester);
    await write(tester, {'header': List.filled(60, '> small').join('\n'), 'body': '', 'footer': ''});
    await tester.pumpAndSettle();
    report('D10', '60 small lines (about 200 mm on paper) are counted as', tester.widget<Text>(find.byKey(const ValueKey('report-designer-pages'))).data);
  });

  test('D11 how the designer reads a line', () {
    for (final line in ['{{ total | upcase }}', '{% if iban != "" %}IBAN {{ iban }}{% endif %}', '{{ a }} or | b']) {
      report('D11', line, ReportVisualLine.parse(line).kind.name);
    }
  });

  testWidgets('D8 a refused layout file', (tester) async {
    await pumpInvoices(tester, money: await seededMoney(),
        picker: (_) async => file(layoutFile('<text>x</text>').replaceAll('<text>x</text>', '<text>x</text><circle/>'), 'l.xml'));
    await openEditor(tester);
    await tapKey(tester, 'report-layout-import');
    report('D8', 'what the person reads', tester.widgetList<Text>(find.descendant(of: find.byType(SnackBar), matching: find.byType(Text))).map((t) => t.data).toList());
  }, skip: const bool.fromEnvironment('NEW'));
}
