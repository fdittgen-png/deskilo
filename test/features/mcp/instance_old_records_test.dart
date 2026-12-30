// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The operator reads which businesses moved away, how big their old records are, how far the question or the deletion is and what holds it
// up, and lets the question come now. There is no button that deletes.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/instance_repository.dart';
import 'package:deskilo/core/demo/data/mcp_admin_repository.dart';
import 'package:deskilo/features/mcp/presentation/diagnostics_screen.dart';
import 'package:deskilo/features/mcp/presentation/widgets/instance_old_records.dart';
import 'package:deskilo/features/workspace/domain/instance_responsibles.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

/// A server that refuses the question or the list.
class _Server extends FakeInstanceRepository {
  Exception? refusal;
  Exception? unread;

  @override
  Future<List<OperatorOldRecords>?> oldRecords() async => unread == null ? super.oldRecords() : throw unread!;

  @override
  Future<void> askOldRecords(String id) async => refusal == null ? super.askOldRecords(id) : throw refusal!;
}

/// One business as the server tells it, with [more] about its deletion.
OperatorOldRecords _row(String id, Map<String, Object?> more) => OperatorOldRecords.fromJson({
  'business': id,
  'name': 'Studio $id',
  'address': 'https://new-server.example.com',
  'moved_at': '2025-11-20T09:00:00Z',
  'rows': 4812,
  'files': 37,
  'asks_at': '2025-12-20T09:00:00Z',
  'rows_gone': 0,
  ...more,
});

/// Opens the tab of the businesses.
Future<void> _open(WidgetTester tester, _Server server, {Size size = const Size(390, 844), Locale? locale, double? textScale}) async {
  await pumpApp(tester, const DiagnosticsScreen(), size: size, locale: locale, textScale: textScale, overrides: standardTestOverrides(
    instance: server,
    secondFactor: FakeSecondFactorRepository(aal2: true, verifiedTotpId: 'factor'),
  ));
  await tester.pumpAndSettle();
  await _tap(tester, 'diagnostics-tab-businesses');
}

/// Presses [key] and lets the page settle.
Future<void> _tap(WidgetTester tester, String key) async {
  final target = find.byKey(ValueKey(key));
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  final l10n = AppLocalizationsEn();
  const id = '3f6d1b0e-52c4-4a87-9be1-c07d85e2a964';

  testWidgets('the question comes now, and is not offered twice', (tester) async {
    await _open(tester, _Server(), locale: const Locale('en'));
    expect(find.text('Last copy: 4,812 records, 37 files.'), findsOneWidget);
    await _tap(tester, 'operator-records-ask-$id');
    expect(find.textContaining('has not answered yet'), findsOneWidget);
    expect(find.byKey(const ValueKey('operator-records-ask-$id')), findsNothing);
  });

  testWidgets('a business that a restored backup brought back is named with its address, at rest or open', (tester) async {
    final server = _Server()..moved = [_row('rests', {'back': true}), _row('open', {'back': false}), _row('gone', {'back': null})];
    await _open(tester, server, locale: const Locale('en'));
    expect(find.textContaining('Studio rests lives at https://new-server.example.com now.'), findsOneWidget);
    expect(find.textContaining('It stays at rest here'), findsOneWidget);
    expect(find.textContaining('Studio open lives at https://new-server.example.com now.'), findsOneWidget);
    expect(find.textContaining('missing on the new server'), findsOneWidget);
    expect(find.byKey(const ValueKey('operator-records-back-gone')), findsNothing);
  });

  testWidgets('a refused question is said, and the list stays', (tester) async {
    final server = _Server()..refusal = const PostgrestException(message: 'no', code: DkCode.dkr27, details: '{"reason": "not_moved"}');
    await _open(tester, server, locale: const Locale('en'));
    await _tap(tester, 'operator-records-ask-$id');
    expect(find.text(l10n.refusalOldNotMoved), findsWidgets);
    expect(find.byKey(const ValueKey('operator-records-ask-$id')), findsOneWidget);
  });

  testWidgets('each stage has its sentence, trouble its words, and nothing deletes', (tester) async {
    const agreed = {'goes_at': '2027-01-05T09:00:00Z'};
    const began = {...agreed, 'began_at': '2027-01-05T09:00:00Z', 'rows_gone': 1200};
    final server = _Server()
      ..moved = [
        _row('asked', const {}),
        _row('agreed', agreed),
        _row('runs', {...began, 'trouble': 'tables: new_table'}),
        _row('files', {...began, 'rows_gone_at': '2027-01-06T09:00:00Z', 'trouble': 'file'}),
        _row('done', {...began, 'rows_gone_at': '2027-01-06T09:00:00Z', 'done_at': '2027-01-07T09:00:00Z'}),
      ];
    await _open(tester, server, locale: const Locale('en'), size: const Size(1440, 2400));
    expect(find.text('The owner agreed. The records are deleted from Jan 5, 2027 on.'), findsOneWidget);
    expect(find.text('The records are being deleted: 1,200 are gone.'), findsOneWidget);
    expect(find.textContaining('does not know what to do with new_table'), findsOneWidget);
    expect(find.text(l10n.operatorRecordsFileLeft), findsOneWidget);
    expect(find.text('Everything was deleted on Jan 7, 2027.'), findsOneWidget);
    expect(find.descendant(of: find.byType(OldRecordsSection), matching: find.bySubtype<ButtonStyleButton>()), findsNothing);
  });

  test('trouble the app does not know is passed on as it is', () {
    expect(oldRecordsTroubleText(l10n, OldRecordsTrouble.fromWire('back')), 'The business is here again. Nothing more of it is deleted, and its files stay.');
    final trouble = OldRecordsTrouble.fromWire('comet: tail');
    expect((trouble.kind, trouble.what), (OldRecordsTroubleKind.error, 'comet: tail'));
    expect(OldRecordsTrouble.fromWire('error: members 23503').what, 'members 23503');
  });

  testWidgets('a failed list is read again; an older server shows nothing; an empty one says so', (tester) async {
    final server = _Server()..unread = Exception('no line');
    await _open(tester, server);
    server.unread = null;
    await _tap(tester, 'operator-records-retry');
    expect(find.byKey(const ValueKey('operator-records')), findsOneWidget);
    await _open(tester, _Server()..moved = null);
    expect(find.byKey(const ValueKey('operator-records')), findsNothing);
    await _open(tester, _Server()..moved = []);
    expect(find.byKey(const ValueKey('operator-records-empty')), findsOneWidget);
  });

  for (final width in [390.0, 1440.0]) {
    testWidgets('it stands in German with large text at ${width.round()} px', (tester) async {
      await _open(tester, _Server(), size: Size(width, 900), locale: const Locale('de'), textScale: 2);
      await tester.ensureVisible(find.byKey(const ValueKey('operator-records-ask-$id')));
      expect(tester.takeException(), isNull);
    });
  }
}
