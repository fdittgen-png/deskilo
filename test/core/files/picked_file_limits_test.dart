// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5145 — each kind of picked file is read under the limit its setting
// says: a file over it is refused before a byte is read, a file under it is
// read, and a changed setting changes the answer. A registry that predates
// a key (an older server) keeps the default.
import 'dart:typed_data';

import 'package:deskilo/core/files/picked_file_limits.dart';
import 'package:deskilo/core/files/picked_file_read.dart';
import 'package:deskilo/core/settings/active_settings.dart';
import 'package:deskilo/core/settings/setting_defaults.g.dart';
import 'package:deskilo/core/settings/settings.dart';
import 'package:file_selector/file_selector.dart' show XFile;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _File extends XFile {
  _File(this.bytes) : super.fromData(bytes, name: 'f');

  final Uint8List bytes;
  bool read = false;

  @override
  Future<int> length() async => bytes.length;

  @override
  Future<Uint8List> readAsBytes() async {
    read = true;
    return bytes;
  }
}

SettingsSet _settings(PickedFileKind kind, int maxBytes) {
  final d = SettingDefinition(
    key: kind.settingKey,
    type: SettingType.integer,
    defaultValue: kind.fallback,
    min: 65536,
    max: 52428800,
    unit: 'bytes',
    group: 'billing',
    scopes: {SettingScope.platform},
  );
  return SettingsSet({d.key: d}, {d.key: maxBytes});
}

void main() {
  test(
    'every kind names its own setting, with the default the registry has',
    () {
      expect(
        {for (final k in PickedFileKind.values) k.settingKey}.length,
        PickedFileKind.values.length,
      );
      expect(
        PickedFileKind.workspaceRestore.fallback,
        SettingDefaults.workspaceRestoreMaxBytes,
      );
      expect(
        PickedFileKind.supplierEInvoice.fallback,
        SettingDefaults.einvoiceInboxMaxBytes,
      );
      expect(
        PickedFileKind.reportDesign.fallback,
        SettingDefaults.reportsDesignImportMaxBytes,
      );
      expect(
        PickedFileKind.assetValuation.fallback,
        SettingDefaults.assetsValuationImportMaxBytes,
      );
    },
  );

  test('no settings, or a registry without the key, keeps the default', () {
    for (final kind in PickedFileKind.values) {
      expect(kind.maxBytesIn(null), kind.fallback);
      expect(kind.maxBytesIn(SettingsSet({}, {})), kind.fallback);
    }
  });

  for (final kind in PickedFileKind.values) {
    test('${kind.name}: over the setting is refused unread, under it is read, '
        'and a changed setting changes the answer', () async {
      final container = ProviderContainer(
        overrides: [
          activeSettingsProvider.overrideWithValue(_settings(kind, 65536)),
        ],
      );
      addTearDown(container.dispose);
      final big = _File(Uint8List(65537));
      final refused = await readPickedBytes(
        big,
        maxBytes: container.read(pickedFileLimitProvider(kind)),
      );
      expect(
        refused,
        isA<FileReadRefused<Uint8List>>().having(
          (r) => r.reason,
          'reason',
          FileReadRefusal.tooLarge,
        ),
      );
      expect(big.read, isFalse);

      final small = _File(Uint8List(65536));
      expect(
        await readPickedBytes(
          small,
          maxBytes: container.read(pickedFileLimitProvider(kind)),
        ),
        isA<FileReadOk<Uint8List>>(),
      );
      expect(small.read, isTrue);

      final raised = ProviderContainer(
        overrides: [
          activeSettingsProvider.overrideWithValue(_settings(kind, 131072)),
        ],
      );
      addTearDown(raised.dispose);
      expect(
        await readPickedBytes(
          big,
          maxBytes: raised.read(pickedFileLimitProvider(kind)),
        ),
        isA<FileReadOk<Uint8List>>(),
      );
      expect(big.read, isTrue);
    });
  }
}
