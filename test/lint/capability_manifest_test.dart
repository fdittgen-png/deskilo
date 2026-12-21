// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1634 — the capability page says exactly what the manifest and the
// repository support: every cited evidence path exists at HEAD, no entry
// claims a scope its evidence cannot reach, and the checked-in page and
// release artifact are what the generator writes for this tree.
//
// The validator is also proved able to fail here: the real manifest with
// one evidence reference pointed at a test that does not exist is
// refused by name. A gate that cannot go red is a comment.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/capability_evidence/evidence.dart';
import '../../tool/capability_evidence/render.dart';

Map<String, Object?> _manifest() =>
    (jsonDecode(File(manifestPath).readAsStringSync()) as Map)
        .cast<String, Object?>();

void main() {
  final ctx = Context.load('.');

  test('the manifest is valid against this tree', () {
    expect(validate(_manifest(), ctx), isEmpty);
  });

  test('the page and the release artifact are up to date', () {
    final projection = project(_manifest(), ctx);
    for (final (path, expected) in [
      (pagePath, renderPage(projection)),
      (releasePath, renderRelease(projection)),
      (webPath, renderWeb(projection)),
    ]) {
      expect(File(path).readAsStringSync(), expected,
          reason: '$path drifted — run `dart run tool/capability_evidence.dart`');
    }
  });

  test('delivered capabilities have a shipped catalogue entry', () {
    final byId = {
      for (final c in _manifest()['capabilities'] as List)
        (c as Map)['id'] as String: c['status'],
    };
    for (final id in [
      'booking', 'membership.allowances', 'statements.shared_expenses',
      'approvals', 'payments.stripe', 'payments.paypal', 'payments.mollie',
      'payments.wero', 'accounting.export', 'einvoice.generate',
      'einvoice.transmit', 'recovery.database_restore', 'demo', //
      // #2333 — the MCP endpoint, its consent and its actions are on
      // master with gated unit and pgTAP evidence; off until an operator
      // switches it on for one installation.
      'mcp.read', 'mcp.write', 'mcp.consent', //
      // #3326 — reconcile delivered outcomes with their bounded evidence.
      'recovery.storage_auth', 'calendar.interchange', //
      'suppliers.lookup', 'purchases.payables', 'purchases.orders',
      'guests.passes', 'bank.reconciliation', 'accounting.connections',
      'tax.hmrc_mtd', 'personal.workspace_separation', 'setup.guide',
      'privacy.member_rights', 'webmcp.browser', //
    ]) {
      expect(byId[id], 'shipped', reason: id);
    }
  });

  group('a country-scoped record', () {
    // The one dated record of the manifest, the Stripe sandbox run, given a
    // country scope in memory: the manifest itself holds none.
    (Map<String, Object?>, Map<String, Object?>) stripeRecord() {
      final m = _manifest();
      final stripe = (m['capabilities'] as List)
          .cast<Map<String, Object?>>()
          .firstWhere((c) => c['id'] == 'payments.stripe');
      final record = (stripe['evidence'] as List)
          .cast<Map<String, Object?>>()
          .firstWhere((e) => e['scope'] == 'provider_sandbox')
        ..addAll({
          'country': 'FR',
          'operation': 'payments',
          'environment': 'sandbox',
          'release': '2026.12.1',
          'channel': 'alpha',
        });
      return (m, record);
    }

    const ref = 'docs/product/evidence/payments.stripe-sandbox-2026-09-25.md';

    test('is valid with all five keys, and the projection carries them', () {
      final (m, _) = stripeRecord();
      expect(validate(m, ctx), isEmpty);
      final stripe = (project(m, ctx)['capabilities'] as List)
          .cast<Map<String, Object?>>()
          .firstWhere((c) => c['id'] == 'payments.stripe');
      final scoped = (stripe['evidence'] as List)
          .cast<Map<String, Object?>>()
          .where((e) => e['country'] == 'FR' && e['environment'] == 'sandbox');
      expect(scoped, hasLength(1));
    });

    test('is refused when it names part of its scope', () {
      final (m, record) = stripeRecord();
      record.remove('channel');
      expect(validate(m, ctx), [
        'payments.stripe: `$ref` names country, operation, environment, '
            'release but not channel',
      ]);
    });

    test('is refused for a country or an operation it cannot qualify', () {
      final (m, record) = stripeRecord();
      record
        ..['country'] = 'NZ'
        ..['operation'] = 'counterSale';
      expect(validate(m, ctx), [
        'payments.stripe: `$ref` names `NZ`, which the catalogue does not',
        'payments.stripe: `$ref` names `counterSale`, which is no operation '
            'a record qualifies',
      ]);
    });

    test('is refused as a production record below a named runtime', () {
      final (m, record) = stripeRecord();
      record['environment'] = 'production';
      expect(validate(m, ctx), [
        'payments.stripe: `$ref` is a production record below a named runtime',
      ]);
    });

    test('is refused on a scope no dated record reaches', () {
      final m = _manifest();
      final booking = ((m['capabilities'] as List).first as Map)
          .cast<String, Object?>();
      (booking['evidence'] as List).cast<Map<String, Object?>>().first['country'] = 'FR';
      expect(validate(m, ctx), [
        'booking: `test/features/reservations/one_place_test.dart` is scoped '
            'to a country but is no dated record',
      ]);
    });
  });

  test('the validator goes red on a cited test that does not exist', () {
    final m = _manifest();
    final booking = ((m['capabilities'] as List).first as Map)
        .cast<String, Object?>();
    final evidence =
        (booking['evidence'] as List).cast<Map<String, Object?>>();
    evidence.first['ref'] = 'test/features/reservations/imaginary_test.dart';
    expect(
      validate(m, ctx),
      ['booking: evidence `test/features/reservations/imaginary_test.dart` '
          'does not exist or is not a recognised reference'],
    );
  });
}
