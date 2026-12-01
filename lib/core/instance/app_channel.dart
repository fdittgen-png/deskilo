// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3732 (K5) -- the channels the apps are distributed on: the client's one
// home of them. The server holds the same list twice in migration 1051 (the
// receipts' check and record_app_availability_v1's), and the settings
// registry holds one `apps.promises_<wire>` per channel;
// test/lint/app_channels_test.dart keeps the three equal.

/// A channel an app of this installation is distributed on.
enum AppChannel {
  web('web'),
  androidPlay('android_play'),
  androidFdroid('android_fdroid'),
  ios('ios'),
  macos('macos'),
  windows('windows');

  const AppChannel(this.wire);

  /// The server's word for the channel.
  final String wire;

  /// The channel the server names [wire], or null for a word this app does
  /// not know: never another channel in its place.
  static AppChannel? fromWire(String wire) {
    for (final channel in values) {
      if (channel.wire == wire) return channel;
    }
    return null;
  }
}
