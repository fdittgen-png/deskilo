// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Writes what the project makes of contracts/me/operations.txt. With --sql it prints the block of the newest migration that names
// the operations a certified app may call. `test/tool/me_contract_test.dart` fails when a file or that block is not what this writes.
import 'dart:io';

import 'me_contract/parse.dart';
import 'me_contract/render.dart';

void main(List<String> args) {
  final contract = parseMeContract(File(meContractPaths.source).readAsStringSync());
  if (args.contains('--sql')) {
    stdout.write(renderSqlBlock(contract));
    return;
  }
  for (final MapEntry(key: path, value: text) in renderMeContract(contract).entries) {
    final file = File(path)..parent.createSync(recursive: true);
    if (!file.existsSync() || file.readAsStringSync() != text) {
      file.writeAsStringSync(text);
      stdout.writeln('wrote $path');
    }
  }
}
