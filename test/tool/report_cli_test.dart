// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #875 — the local report runner works from a cold shell.
//
// `tool/report.dart` is what a person or Claude runs to prove a design
// before it is imported, so it has to work exactly as documented and
// stay pure Dart: the moment it imports Flutter it needs the app's
// toolchain and the whole point is lost. Both are checked here, the
// second by reading the source rather than trusting a comment.
@Timeout(Duration(minutes: 3))
library;

import 'dart:convert';
import 'dart:io';

import 'package:deskilo/features/money/domain/configuration_report_bands.dart';
import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:deskilo/features/money/domain/report_kind.dart';
import 'package:deskilo/features/money/domain/report_layout_file.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/pdf_text.dart';

const _sample = 'tool/report/samples/invoice-fr.xml';

/// `tool/report.dart` compiled ONCE per file (#2601): every `dart run`
/// spawn paid about 9 s of compile; running the kernel keeps the process
/// boundary — exit code, stdout, stderr, a fresh VM per case — and drops
/// the repeated compile. The sources are the same; only the runner differs.
late final Directory _build;
late final String _kernel;

Future<ProcessResult> _run(List<String> args) =>
    Process.run('dart', [_kernel, ...args]);

void main() {
  setUpAll(() async {
    _build = Directory.systemTemp.createTempSync('report-cli-kernel');
    _kernel = '${_build.path}/report.dill';
    final compiled = await Process.run(
      'dart',
      ['compile', 'kernel', 'tool/report.dart', '-o', _kernel],
    );
    expect(compiled.exitCode, 0,
        reason: 'compile failed:\n${compiled.stdout}\n${compiled.stderr}');
  });
  tearDownAll(() => _build.deleteSync(recursive: true));

  test('check refuses a text beside the layout of a file, and render accepts it', () async {
    final file = File('${_build.path}/beside.xml')
      ..writeAsStringSync('<deskilo-report-layout>Thank you<report-layout><body><text>a</text></body></report-layout>'
          '</deskilo-report-layout>');
    final checked = await _run(['check', file.path]);
    expect(checked.exitCode, 2);
    expect(checked.stderr, contains('Thank you'));
    expect((await _run(['render', file.path])).exitCode, 0);
  });

  test('the runner imports no Flutter and no generated l10n', () {
    final src = File('tool/report.dart').readAsStringSync();
    expect(src, isNot(contains("package:flutter")),
        reason: 'the CLI must run without the app toolchain');
    expect(src, isNot(contains('/l10n/')),
        reason: 'the CLI cannot depend on generated localizations');
  });

  test('check renders the sample layout, measures it, and CONFORMS',
      () async {
    final out = Directory.systemTemp.createTempSync('report-cli');
    final pdf = '${out.path}/invoice.pdf';
    final result = await _run(['check', _sample, '--out', pdf]);
    expect(result.exitCode, 0,
        reason: 'stdout:\n${result.stdout}\nstderr:\n${result.stderr}');
    expect(result.stdout, contains('CONFORMS'));
    expect(result.stdout, contains('address field'));
    expect(File(pdf).existsSync(), isTrue);
    expect(String.fromCharCodes(File(pdf).readAsBytesSync().take(5)),
        '%PDF-');
  }, timeout: const Timeout(Duration(minutes: 3)));

  // #3852 — a design made on Letter is rendered and measured on Letter.
  test('check renders a design made on Letter on Letter', () async {
    final out = Directory.systemTemp.createTempSync('report-cli');
    final letter = File('${out.path}/letter.xml')
      ..writeAsStringSync(File(_sample)
          .readAsStringSync()
          .replaceFirst('<report-layout', '<report-layout page="Letter"'));
    final pdf = '${out.path}/letter.pdf';
    final result = await _run(['check', letter.path, '--out', pdf]);
    expect(result.exitCode, 0,
        reason: 'stdout:\n${result.stdout}\nstderr:\n${result.stderr}');
    expect(result.stdout, contains('CONFORMS'));
    // #3981 — the zones it measures are the Letter ones.
    expect(result.stdout, contains('56–77 mm'));
    expect(result.stdout, contains('93–259 mm'));
    final boxes = RegExp(r'/MediaBox\s*\[\s*0\s+0\s+([\d.]+)\s+([\d.]+)')
        .allMatches(latin1.decode(File(pdf).readAsBytesSync()))
        .map((m) => (double.parse(m.group(1)!), double.parse(m.group(2)!)))
        .toSet();
    expect(boxes, {(612.0, 792.0)});
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('a layout that puts ink in the window band FAILS check with exit 1',
      () async {
    final out = Directory.systemTemp.createTempSync('report-cli');
    final bad = File('${out.path}/bad.xml')
      ..writeAsStringSync('''
<report-layout margin="20mm">
  <recipient window="fr"/>
  <body y="60mm"><text>trop haut — dans la fenêtre</text></body>
</report-layout>''');
    final result = await _run(['check', bad.path]);
    expect(result.exitCode, 1, reason: '${result.stdout}');
    expect(result.stdout, contains('ISSUE'));
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('check refuses an attribute no element has, render prints the page', () async {
    final out = Directory.systemTemp.createTempSync('report-cli');
    final design = File('${out.path}/colour.xml')
      ..writeAsStringSync(File(_sample).readAsStringSync().replaceFirst('<text ', '<text colour="red" '));
    final checked = await _run(['check', design.path, '--out', '${out.path}/checked.pdf']);
    expect(checked.exitCode, 2, reason: '${checked.stdout}');
    expect(checked.stderr, contains('/text/@colour'));
    final rendered = await _run(['render', design.path, '--out', '${out.path}/rendered.pdf']);
    expect(rendered.exitCode, 0, reason: '${rendered.stderr}');
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('check takes a file as the app exports it', () async {
    final out = Directory.systemTemp.createTempSync('report-cli');
    final exported = File('${out.path}/exported.xml')
      ..writeAsStringSync(buildReportLayoutFile(
        kind: reportKindById('invoice')!,
        language: '',
        workspaceName: 'Atelier',
        layoutXml: File(_sample).readAsStringSync(),
        exportedAt: DateTime.utc(2026, 12, 23),
      ));
    final result = await _run(['check', exported.path, '--out', '${out.path}/exported.pdf']);
    expect(result.exitCode, 0, reason: '${result.stdout}\n${result.stderr}');
    expect(result.stdout, contains('CONFORMS'));
  }, timeout: const Timeout(Duration(minutes: 3)));

  // #3981 — ink at 60 mm outside the Letter field, and a sixth address
  // line, are reported on Letter.
  test('on Letter, ink at 60 mm outside the field FAILS check with exit 1',
      () async {
    final out = Directory.systemTemp.createTempSync('report-cli');
    final bad = File('${out.path}/bad.xml')
      ..writeAsStringSync('''
<report-layout page="Letter" margin="20mm">
  <recipient window="fr"/>
  <body y="60mm"><text>too high, across the page</text></body>
</report-layout>''');
    final result = await _run(['check', bad.path, '--out', '${out.path}/bad.pdf']);
    expect(result.exitCode, 1, reason: '${result.stdout}');
    expect(result.stdout, contains('between the sender and the flow'));
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('on Letter, a sixth address line is reported by check', () async {
    final out = Directory.systemTemp.createTempSync('report-cli');
    final letter = File('${out.path}/letter.xml')
      ..writeAsStringSync(File(_sample)
          .readAsStringSync()
          .replaceFirst('<report-layout', '<report-layout page="Letter"'));
    final json = '${out.path}/invoice.json';
    expect((await _run(['sample', '--out', json])).exitCode, 0);
    final data = jsonDecode(File(json).readAsStringSync()) as Map;
    Future<ProcessResult> check(String address) {
      File(json).writeAsStringSync(
          jsonEncode({...data, 'client_address': address}));
      return _run(['check', letter.path, '--data', json,
          '--out', '${out.path}/letter.pdf']);
    }

    final five = await check('1 Main Street\nSuite 4\nSpringfield\nUSA');
    expect(five.exitCode, 0, reason: '${five.stdout}');
    final six = await check('1 Main Street\nSuite 4\nSpringfield\nIL 62701\nUSA');
    expect(six.exitCode, 1, reason: '${six.stdout}');
    expect(six.stdout, contains('prints whole in the flow'));
    expect(six.stdout, contains('do not fit'));
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('a layout that cannot be read exits 2 and names the element', () async {
    final out = Directory.systemTemp.createTempSync('report-cli');
    final bad = File('${out.path}/bad.xml')
      ..writeAsStringSync('<report-layout><body><blink/></body></report-layout>');
    final result = await _run(['check', bad.path]);
    expect(result.exitCode, 2);
    expect(result.stderr, contains('report-layout/body/blink'));
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('sample writes every placeholder the engine knows', () async {
    final out = Directory.systemTemp.createTempSync('report-cli');
    final json = '${out.path}/invoice.json';
    final result = await _run(['sample', '--out', json]);
    expect(result.exitCode, 0, reason: '${result.stderr}');
    final data = jsonDecode(File(json).readAsStringSync()) as Map;
    for (final key in InvoicePdfTemplate.placeholders) {
      expect(data.containsKey(key), isTrue, reason: 'sample lacks $key');
    }
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('describe lists the vocabulary a design may use', () async {
    final result = await _run(['describe']);
    expect(result.exitCode, 0);
    for (final word in ['<header', '<recipient', '<body', '<footer', 'mm',
        'px', '%', 'iban', 'lines']) {
      expect(result.stdout, contains(word), reason: word);
    }
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('#2898 — the configuration sample names its level plan, and render '
      'prints it from --images', () async {
    final out = Directory.systemTemp.createTempSync('report-cli');
    final json = '${out.path}/configuration.json';
    final sampled = await _run(
        ['sample', '--kind', 'workspace_configuration', '--out', json]);
    expect(sampled.exitCode, 0, reason: '${sampled.stderr}');
    final rows = (jsonDecode(File(json).readAsStringSync())
        as Map)['configuration_rows'] as List;
    expect(rows.map((r) => (r as Map)['image']), contains('plan-ground'));

    // The configuration's own band markup, as an owner's layout keeps it.
    final layout = File('${out.path}/configuration.xml')
      ..writeAsStringSync('<report-layout margin="20mm"><body><markup>'
          '${configurationReportBands('Configuration').body}'
          '</markup></body></report-layout>');
    final images = Directory('${out.path}/images')..createSync();
    File('${images.path}/plan-ground.png').writeAsBytesSync(base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAACklEQVR4nGMAAQAABQABDQottAAAAABJRU5ErkJggg=='));
    Future<String> render(List<String> extra) async {
      final pdf = '${out.path}/configuration-${extra.length}.pdf';
      final result = await _run(
          ['render', layout.path, '--data', json, '--out', pdf, ...extra]);
      expect(result.exitCode, 0, reason: '${result.stderr}');
      return latin1.decode(File(pdf).readAsBytesSync());
    }

    final image = RegExp(r'/Subtype\s*/Image');
    expect(await render(['--images', images.path]), matches(image));
    expect(await render(const []), isNot(matches(image)),
        reason: 'without the picture the plan is left out, nothing breaks');
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('render numbers the first page for the kind that asks for it', () async {
    final out = Directory.systemTemp.createTempSync('report-cli');
    final layout = File('${out.path}/plain.xml')
      ..writeAsStringSync('<report-layout margin="20mm"><body><text>x</text></body></report-layout>');
    Future<String> render(List<String> extra) async {
      final pdf = '${out.path}/plain.pdf';
      final result = await _run(['render', layout.path, '--out', pdf, ...extra]);
      expect(result.exitCode, 0, reason: '${result.stderr}');
      return pdfPageLines(File(pdf).readAsBytesSync()).single;
    }

    expect(await render(['--kind', 'general_ledger']), contains('Page 1/1'));
    expect(await render(const []), isNot(contains('Page 1/1')));
    expect((await _run(['render', layout.path, '--kind', 'nothing'])).exitCode, 64);
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('describe names the configuration rows and their plan picture',
      () async {
    final result = await _run(['describe']);
    expect(result.stdout, contains('configuration_rows'));
    expect(result.stdout, contains('row.image'));
  }, timeout: const Timeout(Duration(minutes: 3)));
}
