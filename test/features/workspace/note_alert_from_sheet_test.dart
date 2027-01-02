// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A reference to an alert, pressed in a conversation that is read in a sheet, leads to the alerts with nothing over them.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/ui/app_sheet.dart';
import 'package:deskilo/features/workspace/domain/member_note_refs.dart';
import 'package:deskilo/features/workspace/presentation/widgets/note_record_open.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';

void main() {
  testWidgets('the sheet closes before the alerts open', (tester) async {
    await tester.pumpWidget(ProviderScope(overrides: standardTestOverrides(), child: const DeskiloApp()));
    await tester.pumpAndSettle();
    final router = ProviderScope.containerOf(tester.element(find.byType(DeskiloApp))).read(routerProvider)
      ..go('/reserve');
    await tester.pumpAndSettle();
    unawaited(showAppSheet<void>(
      context: tester.element(find.byType(Scaffold).last),
      builder: (_) => Consumer(
        builder: (context, ref, _) => TextButton(
          onPressed: () => openRecordById(context, ref, kind: NoteRecordKind.alert, id: 'evt-1'),
          child: const Text('the alert'),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('the alert'));
    await tester.pumpAndSettle();
    expect(find.text('the alert'), findsNothing);
    // this business keeps its alerts in the calendar, where the address of the messages leads on
    expect(router.state.uri.path, isNot('/reserve'));
  });
}
