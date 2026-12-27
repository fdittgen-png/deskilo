// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The file of a project's work list, from the press on the page to its lines: the rows shown and no other, the columns the
// person may read, and no button without the right to take data out.
import 'dart:convert';

import 'package:deskilo/core/files/file_saver.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'projects_fixture.dart';

const _work = '/money/projects/p-1?part=work';

final _clock = FixedClock(DateTime.utc(2026, 12, 22, 9));

/// Two times that are ready, one of them of a supplier, and a sale on an invoice.
FakeProjectDoor _door() => FakeProjectDoor(
  entries: [
    entry('t-1', 'Time', label: '=Design', minutes: 60)..addAll({'day': '2026-12-21', 'state': 'ready'}),
    entry('t-2', 'Time', supplier: 's-1')..addAll({'state': 'ready', 'cost': null, 'cost_net': 40}),
    entry('s-1', 'Sale', label: 'Poster', sell: 200, invoice: 'd-1')..addAll({'state': 'invoiced'}),
  ],
);

Finder _key(String key) => find.byKey(ValueKey(key));

/// Opens the work at [at] for a person who may also do [also]; the files they save, by name.
Future<Map<String, List<int>>> _open(WidgetTester tester, {String at = _work, Set<WorkspacePermission> also = const {}}) async {
  final saved = <String, List<int>>{};
  await pumpProjects(
    tester,
    _door(),
    at: at,
    size: const Size(1440, 2400),
    clock: _clock,
    permissions: {WorkspacePermission.issueInvoices, ...also},
    more: [
      fileDeliveryModeProvider.overrideWithValue(FileDeliveryMode.direct),
      typedFileSaverProvider.overrideWithValue(({required bytes, required fileName}) async {
        saved[fileName] = bytes;
        return SavedFile(fileName);
      }),
    ],
  );
  return saved;
}

/// Presses the button [key] and answers the lines of the one file it saved.
Future<List<String>> _lines(WidgetTester tester, Map<String, List<int>> saved) async {
  await tester.tap(_key('project-work-export'));
  await settle(tester);
  expect(saved.keys, ['website-2026-12-22.csv']);
  return const LineSplitter().convert(utf8.decode(saved.values.single));
}

void main() {
  testWidgets('the file holds the rows shown and no other, with the costs for who may read them', (tester) async {
    final saved = await _open(
      tester,
      at: '$_work&kind=time',
      also: {WorkspacePermission.exportData, WorkspacePermission.managePurchases},
    );
    expect(_key('project-entry-s-1'), findsNothing);
    final lines = await _lines(tester, saved);
    expect(lines, [
      '"Project","Website"',
      '"Period","All dates"',
      '"Kind","Time"',
      '"Basis","By work day"',
      '',
      '"Date","Kind","Description","Person","Time in minutes","Quantity","Price before VAT","Net sales","State",'
          '"Supplier","Cost before VAT","Cost with VAT"',
      '2026-12-21,"Time","\'=Design",,60,,80.00,80.00,"To invoice",,,',
      '2026-12-12,"Time","Design",,90,,80.00,120.00,"To invoice","Studio Nord",60.00,',
    ]);
  });

  testWidgets('without the right to purchases the file has no cost and no supplier', (tester) async {
    final lines = await _lines(tester, await _open(tester, also: {WorkspacePermission.exportData}));
    expect(lines, [
      '"Project","Website"',
      '"Period","All dates"',
      '"Basis","By work day"',
      '',
      '"Date","Kind","Description","Person","Time in minutes","Quantity","Price before VAT","Net sales","State"',
      '2026-12-21,"Time","\'=Design",,60,,80.00,80.00,"To invoice"',
      '2026-12-12,"Sale","Poster",,,,200.00,200.00,"Invoiced"',
      '2026-12-12,"Time","Design",,90,,80.00,120.00,"To invoice"',
    ]);
  });

  testWidgets('without the right to take data out there is no button', (tester) async {
    final saved = await _open(tester, also: {WorkspacePermission.managePurchases});
    expect(_key('project-entry-t-1'), findsOneWidget);
    expect(_key('project-work-export'), findsNothing);
    expect(saved, isEmpty);
  });
}
