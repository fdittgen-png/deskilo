// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3732 (K5) -- the channels the apps are distributed on live in three
// places, and they are one list: the server's checks (the marked blocks of
// the migration that creates the availability receipts: the table's check and
// record_app_availability_v1's), the platform settings that promise a channel
// (`apps.promises_<channel>`), and the app's AppChannel. A channel added to
// one and not the others would be promised and never receivable, or received
// and never promised.
import 'package:deskilo/core/instance/app_channel.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../tool/settings/seed.dart';
import 'lint_sources.dart';

const _createTable = 'create table public.app_availability_receipts';
const _promisesPrefix = 'apps.promises_';

final _block = RegExp(
  r'-- BEGIN APP CHANNELS[^\n]*\n(.*?)-- END APP CHANNELS',
  dotAll: true,
);
final _quoted = RegExp(r"'([^']*)'");

/// The channel list of every marked block in [sql], in order.
List<Set<String>> channelBlocks(String sql) => [
  for (final m in _block.allMatches(sql))
    {for (final q in _quoted.allMatches(m.group(1)!)) q.group(1)!},
];

/// The channels the setting keys [keys] promise.
Set<String> promisedChannels(Iterable<String> keys) => {
  for (final k in keys)
    if (k.startsWith(_promisesPrefix)) k.substring(_promisesPrefix.length),
};

void main() {
  final app = {for (final c in AppChannel.values) c.wire};

  test('the server, the settings and AppChannel name the same channels', () {
    final migration = sqlFiles('supabase/migrations')
        .lastWhere((f) => f.readAsStringSync().contains(_createTable));
    final blocks = channelBlocks(migration.readAsStringSync());
    expect(
      blocks,
      isNotEmpty,
      reason: '${migration.path} marks no APP CHANNELS block',
    );
    for (final (i, block) in blocks.indexed) {
      expect(
        block,
        app,
        reason: 'block ${i + 1} of ${migration.path} and AppChannel differ',
      );
    }
    final settings = promisedChannels([
      for (final s in liveSettingSeeds) s.row.key,
    ]);
    expect(
      settings,
      app,
      reason: 'the apps.promises_<channel> settings (tool/settings/seed.dart) and AppChannel differ',
    );
  });

  test('a block is read between its markers, a setting by its prefix', () {
    const sql =
        "check (c in (\n  -- BEGIN APP CHANNELS (x)\n  'web', 'ios'\n  -- END APP CHANNELS\n)); 'macos'";
    expect(channelBlocks(sql), [
      {'web', 'ios'},
    ]);
    expect(
      promisedChannels(['apps.promises_web', 'apps.support_window_days']),
      {'web'},
    );
  });

  test('a wire this app does not know is no channel', () {
    expect(AppChannel.fromWire('android_fdroid'), AppChannel.androidFdroid);
    expect(AppChannel.fromWire('android'), isNull);
    expect(AppChannel.fromWire(''), isNull);
  });
}
