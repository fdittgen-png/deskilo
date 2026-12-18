// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo runs in its own root container (DemoWorkspace), so a seam the app wires in main.dart reaches no Demo screen
// unless the Demo wires it too. A seam main wires is in the Demo's container, or the Demo overrides its provider with
// a Demo adapter, or it stands below with the reason the Demo keeps the provider's own default. Settings › Devices
// once listed no board in the Demo for want of `deviceScopeFromApp`.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';

/// Seams the Demo does not wire, and why: the provider's default is the Demo's behaviour.
const _demoKeepsTheDefault = {
  'tillOfflineStoreFromApp': "the offline store writes the device's secure storage; a Demo session leaves no secret behind",
  'tillOfflineDeciderFromApp': 'the Demo keeps no offline store, so there is no unreadable offline data to decide on',
  'tillOfflineEnabledFromApp':
      'offline cash stays off in the Demo, which has no offline store',
  'tillTagReaderFromApp': "the NFC reader is the device's hardware; the Demo sells tagged pieces from its list",
  'tillInvoicePaymentFromApp': 'the Demo takes no payment of an invoice at its till: the action is not offered there',
  'usbLinkHostFromApp': "a board's cable is this computer's hardware; a Demo session shows no port and hosts no board",
  'boardInstallerFromApp': "a board is written over this computer's cable; a Demo session installs no board",
  'boardInstallTargetFromApp': 'a Demo session installs no board, so no board is told where its business is',
  'platformSettingsFromWorkspace': "the personal home's platform settings come from the server; the Demo has no personal home",
  'clientRecordsFromApp':
      'the client records are left off in the Demo (demoFeaturesLeftOff) until their scenario arrives; no screen reads the port there',
};

final _seamName = RegExp(r'\b([a-z]\w*From[A-Z]\w*)\b');

String _sources(String dir) => [
  for (final f in handWrittenDartFiles(dir)) f.readAsStringSync(),
].join('\n');

void main() {
  final main = File('lib/main.dart').readAsStringSync();
  final lib = _sources('lib');
  final demo = _sources('lib/core/demo');
  final seams = {for (final m in _seamName.allMatches(main)) m.group(1)!}
    ..removeWhere((s) => !lib.contains(RegExp('\\b$s\\s*=')));

  /// The provider a seam overrides: `final Override x = yProvider.overrideWith(` (possibly over two lines).
  String? providerOf(String seam) =>
      RegExp('\\b$seam\\s*=\\s*(\\w+Provider)\\s*\\.override')
          .firstMatch(lib)
          ?.group(1);

  /// Whether the Demo overrides [provider] itself (a Demo adapter in place of the app's).
  bool demoOverrides(String? provider) =>
      provider != null &&
      RegExp('\\b$provider\\b(\\([^)]*\\))?\\s*\\.override').hasMatch(demo);

  test('main wires seams (the scan finds them)', () {
    expect(seams, contains('deviceScopeFromApp'));
    expect(seams.length, greaterThan(20));
  });

  test('every seam main wires reaches the Demo, or the Demo keeps the default for a stated reason', () {
    final missing = [
      for (final seam in seams.toList()..sort())
        if (!RegExp('\\b$seam\\b').hasMatch(demo) &&
            !demoOverrides(providerOf(seam)) &&
            !_demoKeepsTheDefault.containsKey(seam))
          '$seam (${providerOf(seam) ?? 'provider not found'})',
    ];
    expect(
      missing,
      isEmpty,
      reason:
          'wire each in the Demo (demo_space_routing.dart), give its provider a Demo adapter, or add it to '
          '_demoKeepsTheDefault with the reason the default is right for the Demo',
    );
  });

  test('a seam kept at its default is still wired by main', () {
    expect(_demoKeepsTheDefault.keys.where((s) => !seams.contains(s)), isEmpty);
  });
}
