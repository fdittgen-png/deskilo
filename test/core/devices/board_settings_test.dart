// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4466 -- a board's settings given in the app: written to its settings partition in the order the provisioning tool
// wrote them, and refused when the board could not hold a value exactly (made-up values only).
import 'package:deskilo/core/devices/esp_rom/board_settings.dart';
import 'package:deskilo/core/devices/esp_rom/nvs_image.dart';
import 'package:flutter_test/flutter_test.dart';

BoardSettings _settings({
  List<BoardNetwork> networks = const [(name: 'Studio', password: 'not-a-real-pass')],
  String server = 'https://example.invalid',
  String publicKey = 'public-test-key',
  String language = 'de',
}) => BoardSettings(role: BoardRole.tag, language: language, networks: networks, server: server, publicKey: publicKey);

void main() {
  test('settings the board holds become its settings partition at 0x9000, in the provisioning order', () {
    final s = _settings(networks: const [(name: 'Studio', password: 'a'), (name: 'Phone', password: 'b')]);
    expect(s.problem, isNull);
    expect(s.values, [
      ('lang', 'de'),
      ('role', 'tag'),
      ('ssid', 'Studio'),
      ('wifi_pass', 'a'),
      ('ssid2', 'Phone'),
      ('wifi_pass2', 'b'),
      ('url', 'https://example.invalid'),
      ('anon', 'public-test-key'),
    ]);
    final image = s.image();
    expect(image.offset, boardSettingsOffset);
    expect(image.bytes, nvsStringPartition(namespace: 'deskilo', values: s.values, size: boardSettingsSize));
  });

  test('a value the board cannot hold exactly is refused, and no partition is built', () {
    expect(_settings(networks: const []).problem, BoardSettingsProblem.noNetwork);
    expect(
      _settings(networks: List.filled(4, (name: 'n', password: 'p'))).problem,
      BoardSettingsProblem.tooManyNetworks,
    );
    expect(_settings(networks: [(name: 'n' * 33, password: '')]).problem, BoardSettingsProblem.networkName);
    expect(
      _settings(networks: const [(name: 'n', password: 'line\nbreak')]).problem,
      BoardSettingsProblem.networkPassword,
    );
    expect(_settings(publicKey: '').problem, BoardSettingsProblem.publicKey);
    expect(_settings(language: 'nl').problem, BoardSettingsProblem.language);
    expect(() => _settings(language: 'nl').image(), throwsStateError);
  });

  test('#4906 a board without Wi-Fi is written without a network: it reaches its installation over its cable', () {
    const usb = BoardSettings(
      role: BoardRole.till,
      language: 'en',
      networks: [],
      server: 'https://example.invalid',
      publicKey: 'public-test-key',
      needsNetwork: false,
    );
    expect(usb.problem, isNull);
    expect(usb.values.map((v) => v.$1), ['lang', 'role', 'url', 'anon']);
    expect(usb.image().bytes, isNotEmpty);
  });

  test('the server is a plain https address, as the board checks it', () {
    for (final ok in ['https://example.invalid', 'https://a.b.example:8443/rest', 'https://localhost']) {
      expect(boardServerOk(ok), isTrue, reason: ok);
    }
    for (final bad in [
      'http://example.invalid',
      'https://user@example.invalid',
      'https://example.invalid/?q',
      'https://example.invalid#f',
      'https://-bad.example',
      'https://example.invalid:0',
      'https://example.invalid:70000',
    ]) {
      expect(boardServerOk(bad), isFalse, reason: bad);
    }
    expect(_settings(server: 'http://example.invalid').problem, BoardSettingsProblem.server);
  });
}
