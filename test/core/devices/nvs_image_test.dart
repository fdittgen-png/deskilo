// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4466 -- the settings partition the app builds is, byte for byte, what ESP-IDF's nvs_partition_gen.py (v5.3) writes for
// the same CSV: the two SHA-256 below are of that tool's output for these made-up values, one partition on one page and one
// that fills three.
import 'package:crypto/crypto.dart' show sha256;
import 'package:deskilo/core/devices/esp_rom/nvs_image.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the CRC is zlib\'s crc32 seeded with 0xFFFFFFFF, as the generator computes it', () {
    // python3 -c "import zlib; print(hex(zlib.crc32(b'123456789', 0xFFFFFFFF)))"
    expect(nvsCrc32('123456789'.codeUnits), 0xd202d277);
  });

  test('one namespace of strings is the generator\'s own partition, byte for byte', () {
    final image = nvsStringPartition(
      namespace: 'deskilo',
      size: 0x6000,
      values: [
        ('lang', 'de'),
        ('role', 'tag'),
        ('ssid', 'Studio Gäste'),
        ('wifi_pass', 'not-a-real-pass-123'),
        ('url', 'https://example.invalid'),
        ('anon', 'public-test-key-0123456789abcdefghijklmnopqrstuvwxyz'),
      ],
    );
    expect(image.length, 0x6000);
    expect(sha256.convert(image).toString(), '193fc9d5fa581a622237cb7d1cc4469ad75c2f685373bf144d501513b7e512b2');
  });

  test('values that fill a page go on to the next as the generator moves them', () {
    final image = nvsStringPartition(
      namespace: 'deskilo',
      size: 0x6000,
      values: [for (var i = 0; i < 40; i++) ('k$i', 'v' * (i * 9))],
    );
    expect(sha256.convert(image).toString(), '716be0d9d89cbbb8b8d71e97aefdff74d7aa6159b6c5ed0a19e2ab6220c78490');
  });

  test('a key or value that does not fit, or more values than the partition holds, is refused', () {
    expect(
      () => nvsStringPartition(namespace: 'deskilo', size: 0x6000, values: [('k' * 16, 'v')]),
      throwsArgumentError,
    );
    expect(
      () => nvsStringPartition(namespace: 'deskilo', size: 0x6000, values: [('k', 'v' * 4000)]),
      throwsArgumentError,
    );
    expect(
      () => nvsStringPartition(
        namespace: 'deskilo',
        size: 0x2000,
        values: [for (var i = 0; i < 40; i++) ('k$i', 'v' * 300)],
      ),
      throwsArgumentError,
    );
  });
}
