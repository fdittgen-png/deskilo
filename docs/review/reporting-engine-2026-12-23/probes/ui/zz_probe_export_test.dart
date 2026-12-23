// PROBE: writes every shipped band design (English) and the sample to a JSON file, for the converter probe.
import 'dart:convert';
import 'dart:io';

import 'package:deskilo/features/money/domain/report_kind.dart';
import 'package:deskilo/features/money/presentation/report_defaults.dart';
import 'package:deskilo/features/money/presentation/report_sample_data.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('export', () {
    final l10n = AppLocalizationsEn();
    final out = <String, Object?>{'sample': sampleReportData(l10n), 'designs': <Object?>[]};
    for (final kind in reportKinds()) {
      for (final p in presetsForDoc(kind.id, l10n)) {
        (out['designs']! as List).add({'kind': kind.id, 'preset': p.id, 'header': p.bands.header, 'continuation': p.bands.continuation, 'body': p.bands.body, 'footer': p.bands.footer});
      }
    }
    File(Platform.environment['BANDS_OUT']!).writeAsStringSync(jsonEncode(out));
  });
}
