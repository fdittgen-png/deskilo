// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #751 — a change of the consent TEXT must ask every account again:
// the text of record (the English fallback in privacy_policy.dart) is
// pinned by a content hash to kPrivacyPolicyVersion. Changing the text
// fails this test until kPrivacyPolicyVersion is bumped (and the pin
// re-recorded) — so re-acceptance can never be forgotten.
import 'dart:io';

import 'package:deskilo/core/l10n/context_l10n.dart';
import 'package:deskilo/core/privacy/privacy_policy.dart';
import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';

/// FNV-1a (32-bit) over the UTF-16 code units — stable across runs
/// and platforms, unlike `Object.hash`.
int _fnv1a(String s) {
  var h = 0x811c9dc5;
  for (final c in s.codeUnits) {
    h ^= c;
    h = (h * 0x01000193) & 0xffffffff;
  }
  return h;
}

/// Version → hash of the text it was accepted for. Add a row for every
/// bump; the current version's row must match the current text.
const _pins = <String, int>{
  '2026-08-30': 2136118761,
  // 2026-09-20 (#1552) — the controller paragraph names the licence, and
  // the licence changed: 0BSD became AGPL-3.0-or-later (ADR 0031). The
  // processing did not change by one field, so this bump asks everybody
  // again for a sentence about terms rather than about data. It is still
  // the right call: a privacy policy that misstates the licence it tells
  // people to verify the code under is a policy that cannot be verified.
  '2026-09-20': 592690133,
  // 2026-10-10 (#2405) — checked against what the guide documents: where
  // the data is depends on the server, messages are open to their
  // participants only and are not end-to-end encrypted, the public
  // profile is voluntary, and push is an outbound flow to the push
  // service. Two sections were added (Messages, Push notifications), so
  // everybody is asked again.
  '2026-10-10': 196460937,
  // 2026-12-27 (#5665) -- how long the profile stays: it goes with the last business only when nothing else of the
  // person needs it, for example a request that waits or access to invoices. Everybody is asked again.
  '2026-12-27': 3296302241,
  // 2026-12-29 -- a business can connect with one on another server: that server receives the name, country and tax
  // number of the business and its server address once an admin invites or agrees, and later the orders. Everybody is asked again.
  '2026-12-29': 1346445918,
};

void main() {
  test('the consent text is pinned to kPrivacyPolicyVersion — a changed '
      'text needs a new version so every account is asked again', () {
    final text = privacySections(englishL10n)
        .map((s) => '${s.title}\n${s.more.isEmpty ? s.body : '${s.body} ${s.more}'}')
        .join('\n\n');
    final hash = _fnv1a(text);
    expect(
      _pins[kPrivacyPolicyVersion],
      hash,
      reason: 'The consent text changed (hash $hash) but '
          'kPrivacyPolicyVersion is still $kPrivacyPolicyVersion. Bump the '
          'version (today\'s date) in lib/core/privacy/privacy_policy.dart, '
          'add "<version>: $hash" to _pins, and mirror the text in the '
          'help ×5, the user guide ×5 and web/privacy.html.',
    );
  });

  test('the server publishes the version of the text: the last migration that ships a notice names it', () {
    // The gate asks for the version the server publishes, so a new version of the app alone would ask nobody.
    final ships = RegExp(
        r"insert into public\.privacy_notices \(space_id, version, manifest, status, published_at\)\s+"
        r"(?:select |values \()null, '(\d{4}-\d{2}-\d{2})'");
    final files = sqlFiles('supabase/migrations').toList()..sort((a, b) => a.path.compareTo(b.path));
    final shipped = [
      for (final f in files) ...ships.allMatches(f.readAsStringSync()).map((m) => m.group(1)),
    ];
    expect(shipped, isNotEmpty);
    expect(shipped.last, kPrivacyPolicyVersion,
        reason: 'Publish the notice under the new version in a migration, as 1459 does.');
  });

  test('the version is a date and the guide link points at the privacy '
      'section', () {
    expect(RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(kPrivacyPolicyVersion),
        isTrue);
    expect(kPrivacyGuideUrl, endsWith('#user.privacy.consent'));
    // The anchor is a section of the user guide, so the site has it.
    expect(
        File('docs/guide/user/04-me-settings.en.md').readAsStringSync(),
        contains('<!-- anchor: user.privacy.consent -->'));
  });
}
