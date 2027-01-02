// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2478 -- the VAT functions answer from the tax reference snapshot the app
// installs at start-up. A test starts on the same bundled copy the app ships
// (`assets/instance/tax_reference.json`), so a test that does not care about
// reference data sees exactly the data of production; one that does installs
// its own set and restores this one.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:deskilo/app/refusals_wiring.dart';
import 'package:deskilo/core/country/postal_geography.dart';
import 'package:deskilo/core/demo/demo_loader.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/help/presentation/help_gate.dart';
import 'package:deskilo/features/task_recorder/presentation/recorder_gate.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/device_answers.dart';
import 'helpers/memory_steps.dart';
import 'helpers/provider_log.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  ActiveTaxReference.install(TaxReferenceSet.parse(
    jsonDecode(File('assets/instance/tax_reference.json').readAsStringSync()),
    origin: TaxReferenceOrigin.bundle,
  ));
  // #3848 — the Demo is a deferred library. Its fetch is a real wait, which
  // a widget test's fake clock never finishes: it is fetched here, once per
  // test file, so entering the Demo in a test is immediate as on a device
  // that already has it.
  await loadDemoLibrary();
  // #4536 — the compile-time copy of the countries an address may name is a deferred library too.
  await PostalGeography.ensureLoaded();
  // #3828 — the in-app help is a deferred library as well.
  await loadHelpLibrary();
  // And so is the task recorder with its two packages.
  await loadRecorder();
  // #3828 — every language besides English is a deferred library too.
  for (final locale in AppLocalizations.supportedLocales) {
    await loadAppLocalizations(locale);
  }
  // #4413 — the features' refusal words, as main.dart registers them.
  registerFeatureRefusals();
  // A question to the device that stays open holds the whole app that asked it, so each test has a device that answers.
  SharedPreferences.setMockInitialValues(const {});
  setUp(answerForTheDeviceOfAnyTest);
  // Without this the app of every test stays in memory until the last test of the process has ended.
  final log = ProviderLog.open();
  final memory = MemorySteps();
  tearDown(() {
    log.empty();
    // after the log is empty, so that the size is what the test leaves behind
    memory.afterTest();
  });
  await testMain();
}
