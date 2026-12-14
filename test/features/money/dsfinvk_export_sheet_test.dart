// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4370 -- the tax export of a German till through the Demo: the shop's week exported is saved as one file, recorded,
// and said with its versions and fingerprint; the same bytes again are said to be a repeat; a period with a till
// still open is refused with "Close every till first"; a file not saved is no export and records nothing; the
// registration sheet lists the till and each TSE with its use, to copy. At 390 and 1440.
import 'dart:typed_data';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/demo_dsfinvk.dart';
import 'package:deskilo/core/files/file_saver.dart';
import 'package:deskilo/features/money/domain/dsfinvk/dsfinvk_period.dart';
import 'package:deskilo/features/money/domain/dsfinvk/dsfinvk_port.dart';
import 'package:deskilo/features/money/presentation/till_drawer/dsfinvk_export_sheet.dart';
import 'package:deskilo/features/money/providers/till_drawer_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();

/// The Demo's port, counting what it records; [refuse] answers the period with the refusal of an open till.
class _Port extends DemoDsfinvk {
  _Port({this.refuse = false});

  final bool refuse;
  int recorded = 0;

  @override
  Future<DsfinvkPeriod> period(String workspaceId, {required DateTime from, required DateTime to}) async {
    if (refuse) throw const PostgrestException(message: 'close every till first', code: DkCode.dkl14, details: '{"reason": "sessions_open"}');
    return super.period(workspaceId, from: from, to: to);
  }

  @override
  Future<DsfinvkRecorded> record(String workspaceId, DsfinvkExportFacts export) {
    recorded++;
    return super.record(workspaceId, export);
  }
}

Future<List<Uint8List>> _open(WidgetTester tester, _Port port, {Size size = const Size(1440, 900), bool saves = true}) async {
  final saved = <Uint8List>[];
  await pumpApp(
    tester,
    Scaffold(body: Builder(builder: (context) => TextButton(
      onPressed: () => showDsfinvkExportSheet(context, workspaceId: 'ws', software: '3.0.0'),
      child: const Text('open'),
    ))),
    size: size,
    overrides: [
      ...standardTestOverrides(),
      dsfinvkPortProvider.overrideWithValue(port),
      typedFileSaverProvider.overrideWithValue(({required bytes, required fileName}) async {
        if (!saves) return const SaveFailed();
        saved.add(bytes);
        return SavedFile(fileName);
      }),
    ],
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return saved;
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(ValueKey(key)));
  await tester.tap(find.byKey(ValueKey(key)));
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
  await tester.pumpAndSettle();
}

String _said(WidgetTester tester) => tester.widget<Text>(find.byKey(const ValueKey('dsfinvk-said'))).data ?? '';

void main() {
  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    testWidgets('the week is exported, saved and recorded; the same bytes again are a repeat (${size.width.toInt()})', (tester) async {
      final port = _Port();
      final saved = await _open(tester, port, size: size);
      await _tap(tester, 'dsfinvk-export');
      expect(saved, hasLength(1));
      expect(port.recorded, 1);
      expect(_said(tester), startsWith(_en.dsfinvkExported('2.4', '18', '').split(',').first));
      expect(_said(tester), isNot(contains(_en.dsfinvkRepeated)));
      await _tap(tester, 'dsfinvk-export');
      expect(saved.last, saved.first, reason: 'the same period, the same bytes');
      expect(_said(tester), contains(_en.dsfinvkRepeated));
    });
  }

  testWidgets('a period with a till still open is refused: close every till first', (tester) async {
    final port = _Port(refuse: true);
    final saved = await _open(tester, port);
    await _tap(tester, 'dsfinvk-export');
    expect(_said(tester), _en.dsfinvkCloseTills);
    expect(saved, isEmpty);
    expect(port.recorded, 0);
  });

  testWidgets('a file not saved is no export: nothing is recorded', (tester) async {
    final port = _Port();
    await _open(tester, port, saves: false);
    await _tap(tester, 'dsfinvk-export');
    expect(_said(tester), _en.dsfinvkNotExported);
    expect(port.recorded, 0);
  });

  testWidgets('the registration sheet lists the till and each TSE with its use, to copy', (tester) async {
    await _open(tester, _Port());
    await _tap(tester, 'dsfinvk-registration');
    expect(find.text(_en.dsfinvkRegistrationIntro), findsOneWidget);
    expect(find.textContaining('TSE tss-a (fiskaly_sign_de_v2 (test))'), findsOneWidget);
    expect(find.textContaining('TSE tss-b'), findsOneWidget);
    expect(find.textContaining(_en.dsfinvkRegInUse), findsWidgets, reason: 'the till and the second TSE are still in use');
    expect(find.text(_en.dsfinvkRegCertification('BSI-K-TR-0000-2026')), findsOneWidget);
    expect(find.byKey(const ValueKey('dsfinvk-registration-copy')), findsOneWidget);
  });
}
