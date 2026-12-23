// Does a document end? One case per run: dart --packages=.dart_tool/package_config.json endless_probe.dart <case>
import 'dart:io';
import 'dart:typed_data';

import 'package:deskilo/features/money/domain/report_layout/layout_render.dart';
import 'package:pdf/widgets.dart' as pw;

pw.Font _ttf(String path) => pw.Font.ttf(ByteData.sublistView(File(path).readAsBytesSync()));

Future<void> main(List<String> args) async {
  final many = List.generate(80, (i) => '<text>line $i</text>').join();
  final lines = List.generate(80, (i) => 'line $i').join('\n');
  final cases = {
    'columns': '<columns><column>$many</column><column><text>r</text></column></columns>',
    'columns-in-box': '<box><columns><column>$many</column><column><text>r</text></column></columns></box>',
    'space-in-box': '<box><spacer size="280mm"/><text>after</text></box>',
    'box-with-height-in-box': '<box><box h="280mm"><text>x</text></box></box>',
    'picture-slot-in-box': '<box><table><col/><row><cell>${lines.replaceAll('\n', ' ' * 1)}${' word' * 6000}</cell></row></table></box>',
    'one-long-row': '<table><col/><row><cell>${'word ' * 6000}</cell></row></table>',
    'markup-columns': '<markup>:::\n$lines\n|||\nright\n:::</markup>',
    'markup-columns-in-box': '<box><markup>:::\n$lines\n|||\nright\n:::</markup></box>',
    'long-text': '<text>${'word ' * 6000}</text>',
  };
  final watch = Stopwatch()..start();
  try {
    final xml = '<report-layout margin="20mm"><body>${cases[args.single]}</body></report-layout>';
    final bytes = await buildLayoutPdf(
      document: renderLayoutDocument(xml, const {}), data: const {}, documentTitle: 't', pageLabel: 'Page',
      baseFont: _ttf('assets/fonts/Roboto-Regular.ttf'), boldFont: _ttf('assets/fonts/Roboto-Bold.ttf'));
    print('${args.single}: printed, ${bytes.length} bytes, ${watch.elapsedMilliseconds} ms');
  } on Object catch (e) {
    print('${args.single}: ${e.toString().split('\n').first} (${watch.elapsedMilliseconds} ms)');
  }
}
