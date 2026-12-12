// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4878 -- the plan editor's objects reach a screen reader by name: the canvas is one named drawing area, and each
// office and desk on it is a node named by its name that a tap selects, as a tap on the drawing does.
import 'package:deskilo/features/editor/presentation/widgets/editor_selection_bar.dart';
import 'package:deskilo/features/plan/domain/grid_geometry.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/screens/level_canvas.dart' show pumpCanvas, seedOffice;

void main() {
  testWidgets(
    'the office and the desk are named to a screen reader, and a tap by name selects the desk',
    (tester) async {
      final semantics = tester.ensureSemantics();
      final plans = await pumpCanvas(
        tester,
        seed: (plans, levelId) async {
          await seedOffice(plans, levelId);
          await plans.createDesk(
            workspaceId: 'ws-1',
            officeId: plans.offices.single.id,
            name: 'Window table',
            rect: const GridRect(x: 4, y: 4, w: 18, h: 4),
          );
        },
      );

      expect(find.semantics.byLabel(plans.offices.single.name), findsOne);
      expect(find.semantics.byLabel('Window table'), findsOne);
      expect(find.byType(EditorSelectionBar), findsNothing);

      tester.semantics.tap(find.semantics.byLabel('Window table'));
      await tester.pump();
      expect(
        find.byType(EditorSelectionBar),
        findsOneWidget,
        reason: 'the desk is selected, its bar raised',
      );
      semantics.dispose();
    },
  );
}
