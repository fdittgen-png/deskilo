// SPDX-License-Identifier: AGPL-3.0-or-later
// #4534 — a privacy notice that names a retention policy shows the period and basis from the record, as current_privacy_notice returns
// it; a policy retired since stays on the notice that names it; a notice that names none states its retention in words.
import 'package:deskilo/features/profile/domain/privacy_notice.dart';
import 'package:deskilo/features/profile/presentation/widgets/privacy_notice_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';

Map<String, dynamic> _reply({Map<String, Object?>? policy, String retention = ''}) => {
  'installation': null,
  'workspace': {
    'id': 'n-1',
    'version': 'v1',
    'published_at': '2026-11-30T10:00:00Z',
    'manifest': {
      'controller': {'name': 'Atelier', 'contact': 'privacy@example.test'},
      'rights_contact': 'privacy@example.test',
      'retention': retention,
      'recipients': <Object?>[],
      if (policy != null) 'retention_policy_id': policy['id'],
    },
    'retention_policy': ?policy,
  },
  'acknowledged': <Object?>[],
};

Future<void> _show(WidgetTester tester, PrivacyNotice notice) =>
    pumpApp(tester, SingleChildScrollView(child: PrivacyNoticeView(notice: notice)));

String _retention(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const ValueKey('privacy-notice-retention'))).data!;

void main() {
  const policy = {'id': 'p-1', 'name': 'Marketing', 'period_months': 36, 'basis': 'Consent, three years', 'retired': false};

  testWidgets('a notice naming a policy shows its period from the record', (tester) async {
    final notice = PrivacyNotices.fromJson(_reply(policy: policy), workspaceId: 'ws-1').workspace!;
    expect(notice.retentionPolicy?.periodMonths, 36);
    await _show(tester, notice);
    expect(_retention(tester), 'Retention: Marketing. 36 months. Consent, three years');
  });

  testWidgets('a retired policy stays on the notice that names it', (tester) async {
    final notice = PrivacyNotices.fromJson(_reply(policy: {...policy, 'retired': true}), workspaceId: 'ws-1').workspace!;
    expect(notice.retentionPolicy?.retired, isTrue);
    await _show(tester, notice);
    expect(_retention(tester), 'Retention: Marketing. 36 months. Consent, three years');
  });

  testWidgets('a policy without a period reads as its basis\'s term', (tester) async {
    final notice = PrivacyNotices.fromJson(
      _reply(policy: {...policy, 'period_months': null, 'basis': 'Limitation of claims'}),
      workspaceId: 'ws-1',
    ).workspace!;
    await _show(tester, notice);
    expect(_retention(tester), 'Retention: Marketing. As long as the basis requires. Limitation of claims');
  });

  testWidgets('a notice naming no policy states its retention in words, and none when it has none', (tester) async {
    final worded = PrivacyNotices.fromJson(_reply(retention: 'Three years after the last visit'), workspaceId: 'ws-1').workspace!;
    expect(worded.retentionPolicy, isNull);
    await _show(tester, worded);
    expect(_retention(tester), 'Retention: Three years after the last visit');

    final silent = PrivacyNotices.fromJson(_reply(), workspaceId: 'ws-1').workspace!;
    await _show(tester, silent);
    expect(find.byKey(const ValueKey('privacy-notice-retention')), findsNothing);
  });
}
