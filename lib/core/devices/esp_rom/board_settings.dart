// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4466 -- what a board needs to reach its business, given in the app and written to the board's settings partition over
// the same USB link as its firmware: up to three Wi-Fi networks in the order it tries them, the server and its public key
// (the app's own), its use and the language of its screen. The limits are the board's (firmware/till/main/cfg.h) and the
// checks those of tools/till_provision.py: a value the board cannot hold exactly is refused here, never cut there.
import 'dart:convert';

import 'package:meta/meta.dart' show visibleForTesting;

import 'esp_rom_loader.dart';
import 'nvs_image.dart';

/// What the board is for; `auto` is chosen later in Settings > Devices, without a new flash.
enum BoardRole { till, roll, tag, seat, kiosk, auto }

/// The languages the board's screen speaks.
const _languages = ['en', 'de', 'fr', 'es', 'it'];

/// Where the settings partition is in every board's partition table, and its size.
const int boardSettingsOffset = 0x9000, boardSettingsSize = 0x6000;

/// Why settings are not written.
enum BoardSettingsProblem { noNetwork, tooManyNetworks, networkName, networkPassword, server, publicKey, language }

typedef BoardNetwork = ({String name, String password});

class BoardSettings {
  const BoardSettings({
    required this.role,
    required this.language,
    required this.networks,
    required this.server,
    required this.publicKey,
    this.needsNetwork = true,
    this.revision = 0,
  });

  final BoardRole role;
  final String language;
  final List<BoardNetwork> networks;
  final String server;
  final String publicKey;

  /// #4906 -- false for a board without Wi-Fi (it reaches its installation over its USB cable): no network is asked for.
  final bool needsNetwork;

  /// #5127 -- which writing of the settings this is (0: none named): the board says it back once it is ready, so the app
  /// knows it started on these settings and not on older ones.
  final int revision;

  static const _netKeys = [('ssid', 'wifi_pass'), ('ssid2', 'wifi_pass2'), ('ssid3', 'wifi_pass3')];

  /// The first thing that keeps these settings from the board, or null when it holds them exactly.
  BoardSettingsProblem? get problem {
    if (networks.isEmpty && needsNetwork) return BoardSettingsProblem.noNetwork;
    if (networks.length > _netKeys.length) return BoardSettingsProblem.tooManyNetworks;
    for (final n in networks) {
      if (n.name.trim().isEmpty || !_fits(n.name, 32)) return BoardSettingsProblem.networkName;
      if (!_fits(n.password, 64)) return BoardSettingsProblem.networkPassword;
    }
    if (!_fits(server, 95) || !boardServerOk(server)) return BoardSettingsProblem.server;
    if (publicKey.isEmpty || !_fits(publicKey, 199)) return BoardSettingsProblem.publicKey;
    if (!_languages.contains(language)) return BoardSettingsProblem.language;
    return null;
  }

  /// The settings as the partition holds them, in the order tools/till_provision.py writes them.
  List<(String, String)> get values => [
    ('lang', language),
    ('role', role.name),
    for (var i = 0; i < networks.length; i++) ...[
      (_netKeys[i].$1, networks[i].name),
      (_netKeys[i].$2, networks[i].password),
    ],
    ('url', server),
    ('anon', publicKey),
    if (revision > 0) ('rev', '$revision'),
  ];

  /// The settings partition to write with the firmware. Throws [StateError] when [problem] is not null.
  EspImage image() {
    final p = problem;
    if (p != null) throw StateError('board settings refused: ${p.name}');
    return (
      offset: boardSettingsOffset,
      bytes: nvsStringPartition(namespace: 'deskilo', values: values, size: boardSettingsSize),
    );
  }
}

bool _fits(String v, int max) => !v.contains(RegExp('[\r\n\u0000]')) && utf8.encode(v).length <= max;

const _label = r'(?!-)[A-Za-z0-9-]{1,63}(?<!-)';
final _server = RegExp('^https://(?=[^:/]{1,253}(?::|/|\$))$_label(?:\\.$_label)*(?::(\\d{1,5}))?(?:/[!-~]*)?\$');

@visibleForTesting
/// An address the board accepts as its server (the firmware's server_url_ok): plain https, a host, an optional port and
/// path, no user, query or fragment.
bool boardServerOk(String url) {
  final m = _server.firstMatch(url);
  if (m == null || RegExp(r'[@?#\\]').hasMatch(url)) return false;
  final port = m.group(1);
  return port == null || (int.parse(port) >= 1 && int.parse(port) <= 65535);
}
