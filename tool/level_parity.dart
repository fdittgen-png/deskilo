// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3707 -- writes the level parity pgTAP (tool/level_parity/render.dart) to its file.
//
//   dart run tool/level_parity.dart
import 'dart:convert';
import 'dart:io';

import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';

import 'level_parity/render.dart';

/// The committed pgTAP file.
const levelParityFile = 'supabase/tests/database/780_setup_level_parity.sql';

void main() {
  // the EU membership of a country comes from the bundled tax reference, as the app reads it at start-up
  ActiveTaxReference.install(
    TaxReferenceSet.parse(
      jsonDecode(File('assets/instance/tax_reference.json').readAsStringSync()),
    ),
  );
  final file = File(levelParityFile);
  final text = renderLevelParityPgtap(levelParityFile);
  if (!file.existsSync() || file.readAsStringSync() != text) {
    file.writeAsStringSync(text);
    stdout.writeln('wrote $levelParityFile');
  }
}
