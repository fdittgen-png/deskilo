// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4735 -- the installation's own features: the person's calendar and the personal shell are on when the installation
// says on, off when it says off, and the built-in default stands while it has not said it (a read that fails). The
// platform owner's switches show each one and switch it; the server's keys are the app's.
import 'dart:io';

import 'package:deskilo/core/session/session_source.dart';
import 'package:deskilo/features/me/providers/me_providers.dart';
import 'package:deskilo/features/me/providers/personal_shell_providers.dart';
import 'package:deskilo/features/workspace/domain/installation_features.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/presentation/widgets/installation_features_sheet.dart';
import 'package:deskilo/features/workspace/providers/instance_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';

class _Installation implements InstallationFeaturesRepository {
  _Installation(this.flags, {this.fails = false});

  Map<String, bool> flags;
  final bool fails;
  final switched = <String>[];

  @override
  Future<Map<String, bool>> read() async {
    if (fails) throw Exception('offline');
    return {...flags};
  }

  @override
  Future<Map<String, bool>> set(
    WorkspaceFeature feature, {
    required bool on,
  }) async {
    switched.add('${feature.dbKey}=$on');
    flags = {...flags, feature.dbKey: on};
    return {...flags};
  }
}

Future<ProviderContainer> _read(
  _Installation installation, {
  String? signedIn = 'owner',
}) async {
  final container = ProviderContainer(
    overrides: [
      installationFeaturesRepositoryProvider.overrideWithValue(installation),
      sessionStateProvider.overrideWith((ref) => Stream.value(signedIn)),
    ],
  );
  addTearDown(container.dispose);
  // Riverpod pauses what nobody listens to; the app's screens listen.
  container.listen(installationFeaturesProvider, (_, _) {});
  await container
      .read(installationFeaturesProvider.future)
      .then((_) {}, onError: (_) {});
  return container;
}

void main() {
  final builtIn = effectiveFeatures(
    resolveEnabledFeatures(platformFeaturesOnByDefault),
  );

  test('on when the installation says on, off when it says off', () async {
    final on = await _read(
      _Installation({'meCalendar': true, 'personalShell': true}),
    );
    expect(on.read(meCalendarEnabledProvider), isTrue);
    expect(on.read(personalShellEnabledProvider), isTrue);
    final off = await _read(
      _Installation({'meCalendar': false, 'personalShell': false}),
    );
    expect(off.read(meCalendarEnabledProvider), isFalse);
    expect(off.read(personalShellEnabledProvider), isFalse);
  });

  test(
    'the built-in default stands while the installation has not said it',
    () async {
      final failed = await _read(_Installation(const {}, fails: true));
      expect(
        failed.read(meCalendarEnabledProvider),
        builtIn.contains(WorkspaceFeature.meCalendar),
      );
      expect(
        failed.read(personalShellEnabledProvider),
        builtIn.contains(WorkspaceFeature.personalShell),
      );
      expect(
        installationFeatureOn(const {}, WorkspaceFeature.meCalendar),
        builtIn.contains(WorkspaceFeature.meCalendar),
        reason: 'a server before 1135 answers no key',
      );
      // #4735 -- the owner's decision (9 Dec): the calendar is on until the installation says otherwise
      expect(builtIn.contains(WorkspaceFeature.meCalendar), isTrue);
      expect(builtIn.contains(WorkspaceFeature.personalShell), isFalse);
    },
  );

  test('signed out, nothing is read and the built-in default stands', () async {
    final installation = _Installation({'meCalendar': true}, fails: true);
    final out = await _read(installation, signedIn: null);
    expect(
      out.read(meCalendarEnabledProvider),
      builtIn.contains(WorkspaceFeature.meCalendar),
    );
  });

  test('the server decides the same flags for the installation as the app', () {
    final sql = File('supabase/schema/functions/installation_feature_keys.sql')
        .readAsStringSync();
    final keys = RegExp(r"array\[([^\]]*)\]").firstMatch(sql)!.group(1)!;
    expect(
      {for (final m in RegExp(r"'(\w+)'").allMatches(keys)) m.group(1)},
      {for (final f in installationFeatures) f.dbKey},
    );
  });

  testWidgets('the platform owner sees each switch and switches it', (
    tester,
  ) async {
    final installation = _Installation({
      'meCalendar': false,
      'personalShell': false,
    });
    await pumpApp(
      tester,
      const Material(child: InstallationFeaturesSheet()),
      overrides: [
        installationFeaturesRepositoryProvider.overrideWithValue(installation),
        sessionStateProvider.overrideWith((ref) => Stream.value('owner')),
      ],
    );
    await tester.pumpAndSettle();
    final calendar = find.byKey(
      const ValueKey('installation-feature-meCalendar'),
    );
    expect(calendar, findsOneWidget);
    expect(
      find.byKey(const ValueKey('installation-feature-personalShell')),
      findsOneWidget,
    );
    expect(tester.widget<SwitchListTile>(calendar).value, isFalse);
    await tester.tap(calendar);
    await tester.pumpAndSettle();
    expect(installation.switched, ['meCalendar=true']);
    expect(
      tester.widget<SwitchListTile>(calendar).value,
      isTrue,
      reason: 'read again after the switch',
    );
  });
}
