// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A hundred plans in the creation wizard on the smallest window with large text and an open keyboard: every plan and the
// final action stay reachable.
import 'package:deskilo/core/ui/wizard_scaffold.dart';
import 'package:deskilo/features/workspace/domain/workspace_template.dart';
import 'package:deskilo/features/workspace/presentation/widgets/template_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';

void main() {
  testWidgets('a hundred plans, large text, a small window: each plan and the final action are reachable', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = FakeWorkspaceRepository();
    repo.templates.addAll([
      for (var i = 10; i < 110; i++)
        WorkspaceTemplate(id: 'id-$i', key: 'p$i', name: 'A plan with a long name $i', tags: ['A long tag $i']),
    ]);
    var finished = false;
    String? selected;
    await tester.pumpWidget(
      ProviderScope(
        overrides: standardTestOverrides(workspace: repo),
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2), viewInsets: const EdgeInsets.only(bottom: 100)),
            child: child!,
          ),
          home: WizardScaffold(
            title: 'Create',
            scrollForm: true,
            formMaxWidth: double.infinity,
            steps: const [(name: 'plans', label: 'Plans')],
            index: 0,
            onFinish: () => finished = true,
            body: TemplatePicker(selectedId: null, onChanged: (id) => selected = id),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final all = find.byKey(const ValueKey('template-picker-show-all'));
    await tester.ensureVisible(all);
    await tester.tap(all);
    await tester.pumpAndSettle();
    final last = find.byKey(const ValueKey('template-p109'));
    await tester.ensureVisible(last);
    await tester.tap(last);
    expect(selected, 'id-109');
    final finish = find.byKey(const ValueKey('wizard-finish'));
    await tester.ensureVisible(finish);
    await tester.tap(finish);
    expect(finished, isTrue);
    expect(tester.takeException(), isNull);
  });
}
