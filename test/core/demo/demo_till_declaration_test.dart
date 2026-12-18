// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5230 -- the Demo's till reads its declaration from the business's settings, the value the settings editor shows: the
// French businesses (the home space and the Épicerie du Marché) declare `none` as their own setting value, and the
// readiness says the same; a change to `register_required` is read on the next readiness, every operation unavailable
// with the server's note, as no fiscal adapter runs in the Demo.
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/routing/demo_space_till_ports.dart' show demoFiscalObligationKey;
import 'package:deskilo/core/settings/settings.dart' show SettingOrigin;
import 'package:deskilo/features/money/providers/till_providers.dart';
import 'package:deskilo/features/workspace/providers/settings_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_outbox_journeys.dart' show withDemoSession;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized(); // the registry is read from the app's bundled asset
  test('the French Demo businesses declare none, and the readiness reads that one value', () => withDemoSession((fixture, outbox, c) async {
    c.listen(currentWorkspaceProvider, (_, _) {});
    await c.read(currentWorkspaceProvider.future);
    final settings = c.read(settingsSourceProvider);
    for (final ws in [demoFirstSpaceId, demoShopSpaceId]) {
      final set = await settings.load(ws);
      expect(set.effective[demoFiscalObligationKey], 'none', reason: ws);
      expect(set.originOf(demoFiscalObligationKey), SettingOrigin.workspace, reason: '$ws declares it itself');
    }

    final till = c.read(tillPortProvider);
    final before = await till.readiness(demoFirstSpaceId);
    expect(before.country, 'FR');
    expect(before.fiscalObligation, 'none');
    expect(before.ready, isTrue);

    await c.read(settingsRepositoryProvider).setValue(
      workspaceId: demoFirstSpaceId,
      key: demoFiscalObligationKey,
      value: 'register_required',
    );
    final after = await till.readiness(demoFirstSpaceId);
    expect(after.fiscalObligation, 'register_required');
    expect(after.ready, isFalse);
    expect(after.operations, isNotEmpty);
    expect(after.operations.every((o) => !o.supported && o.note.isNotEmpty), isTrue);
  }));
}
