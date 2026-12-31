// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo runs in its own root container (DemoWorkspace), so a seam the app wires in whole_app.dart reaches no Demo
// screen unless the Demo wires it too. A seam the app wires is in the Demo's container, or the Demo overrides its provider with
// a Demo adapter, or it stands below with the reason the Demo keeps the provider's own default. Settings › Devices
// once listed no board in the Demo for want of `deviceScopeFromApp`.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';

/// Seams the Demo does not wire, and why: the provider's default is the Demo's behaviour.
const _demoKeepsTheDefault = {
  'waitingFiguresFromServer': 'the Demo has no server: each source of What needs you reads its own list',
  'classFilterNamesFromApp':
      'the Demo wires classFilterNamesFromDemo in its place: its figures know a room by its name, not by an id',
  'tillOfflineStoreFromApp': "the offline store writes the device's secure storage; a Demo session leaves no secret behind",
  'timeDraftStoreFromApp':
      "the Demo wires timeDraftsOfVisitFromApp in its place: a visit's timer writes nothing on the device",
  'tillOfflineDeciderFromApp': 'the Demo keeps no offline store, so there is no unreadable offline data to decide on',
  'rosterOutboxOwnerFromApp':
      "the Demo's roster never loses an answer, so it keeps nothing on the device: no owner, no queue",
  'tillOfflineEnabledFromApp':
      'offline cash stays off in the Demo, which has no offline store',
  'tillTagReaderFromApp': "the NFC reader is the device's hardware; the Demo sells tagged pieces from its list",
  'tillInvoicePaymentFromApp': 'the Demo takes no payment of an invoice at its till: the action is not offered there',
  'usbLinkHostFromApp': "a board's cable is this computer's hardware; a Demo session shows no port and hosts no board",
  'boardInstallerFromApp': "a board is written over this computer's cable; a Demo session installs no board",
  'boardInstallTargetFromApp': 'a Demo session installs no board, so no board is told where its business is',
  'platformSettingsFromWorkspace': "the personal home's platform settings come from the server; the Demo has no personal home",
};

final _seamName = RegExp(r'\b([a-z]\w*From[A-Z]\w*)\b');

/// The seams defined under lib/, each with the provider it overrides: `final Override x = yProvider.overrideWith(`
/// (possibly over two lines), or null where it overrides none. Every file is read once, and searched only when it may
/// define one: a search per seam through all of lib/ took twenty seconds.
Map<String, String?> _definedSeams() {
  final mayDefine = RegExp(r'From[A-Z]\w*\s*=');
  final definition = RegExp(r'\b([a-z]\w*From[A-Z]\w*)\s*=(?:\s*(\w+Provider)\s*\.override)?');
  final out = <String, String?>{};
  for (final f in handWrittenDartFiles('lib')) {
    final text = f.readAsStringSync();
    if (!text.contains(mayDefine)) continue;
    for (final m in definition.allMatches(text)) {
      out[m.group(1)!] ??= m.group(2);
    }
  }
  return out;
}

/// The Demo's own code as one text.
String _demoCode() => [
  for (final f in handWrittenDartFiles('lib/core/demo')) f.readAsStringSync(),
].join('\n');

void main() {
  final app = File('lib/app/whole_app.dart').readAsStringSync();
  final defined = _definedSeams();
  final demo = _demoCode();
  final seams = {for (final m in _seamName.allMatches(app)) m.group(1)!}
    ..retainWhere(defined.containsKey);

  /// Whether the Demo overrides [provider] itself (a Demo adapter in place of the app's).
  bool demoOverrides(String? provider) =>
      provider != null &&
      RegExp('\\b$provider\\b(\\([^)]*\\))?\\s*\\.override').hasMatch(demo);

  test('the app wires seams (the scan finds them)', () {
    expect(seams, contains('deviceScopeFromApp'));
    expect(seams.length, greaterThan(20));
  });

  test('every seam the app wires reaches the Demo, or the Demo keeps the default for a stated reason', () {
    final missing = [
      for (final seam in seams.toList()..sort())
        if (!RegExp('\\b$seam\\b').hasMatch(demo) &&
            !demoOverrides(defined[seam]) &&
            !_demoKeepsTheDefault.containsKey(seam))
          '$seam (${defined[seam] ?? 'provider not found'})',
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
