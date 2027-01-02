// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The cards of the setup guide say what to do next: every text on them, a button's too, is read on the colour it stands
// on, in each theme.
import 'package:deskilo/app/theme.dart';
import 'package:deskilo/features/workspace/domain/setup_status.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/presentation/widgets/setup_guide_rows.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/theme/seat_state_contrast_test.dart' show contrastRatio;
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

/// A business that still writes its first invoice, [can] as the server answers it.
SetupStatus _status(Map<String, Object?> can) => SetupStatus.fromJson({
  'first_goal': {'goal': 'class_booking', 'steps': ['session_services'], 'reached': false, 'can': can},
  'steps': [
    for (final value in ['missing', 'default'])
      {
        'step': value == 'missing' ? 'session_services' : 'legal_identity',
        'milestone': 'bookable',
        'required': false,
        'state': 'needs_configuration',
        'value': value,
        'route': '/setup/step/session_services',
      },
  ],
  'milestones': [
    {'milestone': 'bookable', 'applies': true, 'required': 0, 'ready': 0, 'reached': true},
  ],
});

/// The colour the text at [element] stands on: the nearest surface around it that is not see-through.
Color _under(Element element) {
  Color? found;
  element.visitAncestorElements((at) {
    final color = switch (at.widget) {
      Material(:final color?) => color,
      _ => null,
    };
    if (color != null && color.a == 1) found = color;
    return found == null;
  });
  return found!;
}

void main() {
  final themes = {'light': DeskiloTheme.light(), 'dark': DeskiloTheme.dark(), 'warm': DeskiloTheme.warm()};
  for (final MapEntry(key: name, value: theme) in themes.entries) {
    testWidgets('every text on the setup cards is read in the $name theme', (tester) async {
      final status = _status({'state': 'ready', 'missing': null, 'step': null});
      final lacking = _status({'state': 'missing', 'missing': 'service', 'step': 'session_services'});
      await pumpApp(
        tester,
        Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                for (final step in status.steps)
                  for (final missing in [null, 'There is no service yet.'])
                    SetupNextCard(
                      step: step,
                      neededFor: status.steps.first,
                      selected: false,
                      missing: missing,
                      onOpen: () {},
                      onKeep: () {},
                    ),
                SetupReadyCard(workspaceId: 'ws-1', goal: status.firstGoal!),
                SetupReadyCard(workspaceId: 'ws-1', goal: lacking.firstGoal!),
              ],
            ),
          ),
        ),
        theme: theme,
        size: const Size(800, 1600),
        overrides: [
          ...standardTestOverrides(),
          enabledFeaturesSyncProvider.overrideWithValue({WorkspaceFeature.setupGuide, WorkspaceFeature.demoMode}),
        ],
      );
      await tester.pumpAndSettle();
      final low = <String>[];
      final texts = find.descendant(of: find.byType(Card), matching: find.byType(RichText));
      for (final element in texts.evaluate()) {
        final span = (element.renderObject! as RenderParagraph).text;
        final ratio = contrastRatio(span.style!.color!, _under(element));
        if (ratio < 4.5) low.add('${span.toPlainText()}: ${ratio.toStringAsFixed(1)}');
      }
      expect(texts, findsAtLeast(8));
      expect(low, isEmpty);
    });
  }
}
