// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4735, #4758 -- the installation decides the personal shell, and only it: on as the installation says, off as it says,
// the built-in default while it has said nothing, signed out, or cannot be read. The Me functions are no installation
// flag since #4758: an installation that says the calendar is off hides nothing. The server names the same keys.
import 'dart:io';

import 'package:deskilo/core/session/session_source.dart';
import 'package:deskilo/features/me/providers/me_providers.dart';
import 'package:deskilo/features/me/providers/personal_shell_providers.dart';
import 'package:deskilo/features/workspace/domain/installation_features.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/presentation/widgets/installation_features_sheet.dart';
import 'package:deskilo/features/workspace/providers/instance_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';


class _Installation implements InstallationFeaturesRepository {
  _Installation(this.flags, {this.fails = false});

  final Map<String, bool> flags;
  final bool fails;

  final switched = <String>[];

  @override
  Future<Map<String, bool>> read() async {
    if (fails) throw Exception('offline');
    return {...flags};
  }

  @override
  Future<Map<String, bool>> set(WorkspaceFeature feature, {required bool on}) async {
    switched.add('${feature.dbKey}=$on');
    flags[feature.dbKey] = on;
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

  test('the personal shell is on when the installation says on, off when it says off', () async {
    expect(
      (await _read(_Installation({'personalShell': true})))
          .read(personalShellEnabledProvider),
      isTrue,
    );
    expect(
      (await _read(_Installation({'personalShell': false})))
          .read(personalShellEnabledProvider),
      isFalse,
    );
  });

  test('an installation that never chose serves the new Me', () async {
    expect((await _read(_Installation(const {}))).read(personalShellEnabledProvider), isTrue);
  });

  test(
    'the built-in default stands while the installation has not said it',
    () async {
      final failed = await _read(_Installation(const {}, fails: true));
      expect(
        failed.read(personalShellEnabledProvider),
        builtIn.contains(WorkspaceFeature.personalShell),
      );
      final out = await _read(
        _Installation({'personalShell': true}),
        signedIn: null,
      );
      expect(
        out.read(personalShellEnabledProvider),
        builtIn.contains(WorkspaceFeature.personalShell),
        reason: 'signed out, nothing is read',
      );
    },
  );

  test('#4758: the calendar is no installation flag: an installation saying off hides nothing', () async {
    final off = await _read(
      _Installation({'meCalendar': false, 'personalShell': false}),
    );
    expect(off.read(meCalendarEnabledProvider), isTrue);
    expect(installationFeatures.map((f) => f.dbKey), ['personalShell', 'availabilitySearch']);
  });

  test('the server decides the same flags for the installation as the app', () {
    final sql = File('supabase/schema/functions/installation_feature_keys.sql')
        .readAsStringSync();
    final keys = RegExp(r'array\[([^\]]*)\]').firstMatch(sql)!.group(1)!;
    expect(
      {for (final m in RegExp(r"'(\w+)'").allMatches(keys)) m.group(1)},
      {for (final f in installationFeatures) f.dbKey},
    );
  });

  testWidgets('#2833 the platform owner switches the availability search on under Features of this installation',
      (tester) async {
    final installation = _Installation({'personalShell': false, 'availabilitySearch': false});
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          installationFeaturesRepositoryProvider.overrideWithValue(installation),
          sessionStateProvider.overrideWith((ref) => Stream.value('owner')),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: InstallationFeaturesSheet()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Search for availability'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('installation-feature-availabilitySearch')));
    await tester.pumpAndSettle();
    expect(installation.switched, ['availabilitySearch=true']);
    final tile = tester.widget<SwitchListTile>(find.byKey(const ValueKey('installation-feature-availabilitySearch')));
    expect(tile.value, isTrue);
  });
}
