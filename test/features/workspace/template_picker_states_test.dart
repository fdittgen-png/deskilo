// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1660 — a template request that is still out, or that failed, is not an
// empty library: the picker says which it is under the empty plan, and a
// retry asks again.
import 'dart:async';

import 'package:deskilo/features/workspace/domain/workspace_template.dart';
import 'package:deskilo/features/workspace/presentation/widgets/template_picker.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';

/// Answers each templates request from [answers], in order.
class _ScriptedWorkspace extends FakeWorkspaceRepository {
  _ScriptedWorkspace(this.answers);
  final List<Future<List<WorkspaceTemplate>> Function()> answers;
  int calls = 0;

  @override
  Future<List<WorkspaceTemplate>> fetchWorkspaceTemplates() =>
      answers[calls++]();
}

Future<void> _pump(WidgetTester tester, FakeWorkspaceRepository repo) async {
  await tester.pumpWidget(
    ProviderScope(
      // The app's own automatic retry would answer before the person
      // does; this test is about what a failure looks like.
      retry: (_, _) => null,
      overrides: standardTestOverrides(workspace: repo),
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: TemplatePicker(selectedId: null, onChanged: (_) {}),
          ),
        ),
      ),
    ),
  );
}

void main() {
  const tiny = WorkspaceTemplate(id: 'tpl-tiny', key: 'tiny', name: 'Tiny');

  testWidgets('still loading: it says so under the empty plan', (tester) async {
    final pending = Completer<List<WorkspaceTemplate>>();
    await _pump(tester, _ScriptedWorkspace([() => pending.future]));
    await tester.pump();
    expect(
      find.byKey(const ValueKey('template-picker-loading')),
      findsOneWidget,
    );
    expect(find.text('Empty plan'), findsOneWidget);
    pending.complete(const [tiny]);
    await tester.pumpAndSettle();
    expect(find.text('Tiny'), findsOneWidget);
  });

  testWidgets('a failure says so under the empty plan, and a retry asks '
      'again', (tester) async {
    final repo = _ScriptedWorkspace([
      () async => throw Exception('offline'),
      () async => const [tiny],
    ]);
    await _pump(tester, repo);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('template-picker-failed')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('read-failure')), findsOneWidget);
    expect(find.text('Empty plan'), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byKey(const ValueKey('template-picker-failed')),
        matching: find.byType(TextButton),
      ),
    );
    await tester.pumpAndSettle();
    expect(repo.calls, 2);
    expect(find.byKey(const ValueKey('template-picker-failed')), findsNothing);
    expect(find.text('Tiny'), findsOneWidget);
    expect(find.text('Empty plan'), findsOneWidget);
  });
}
