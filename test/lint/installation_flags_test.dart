// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4735 -- a flag of the person's own layer is the installation's decision: it is read through installationFeatureOn
// (features/workspace/domain/installation_features.dart), never from the app's built-in defaults alone. The built-in
// defaults (platformFeaturesOnByDefault) are read only where no installation answers yet or where a business's flags
// are resolved; a new reader of them is a flag that ignores the installation.
import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';

const _reviewed = {
  // the registry itself
  'lib/features/workspace/domain/workspace_feature.dart',
  // the one reader of the installation's flags: its fallback while the installation has not said it
  'lib/features/workspace/domain/installation_features.dart',
  // a business's flags while its workspace loads, or when there is none
  'lib/features/workspace/providers/workspace_core_providers.dart',
  // the Demo's businesses, created with the defaults
  'lib/core/demo/data/workspace_repository.dart',
  // the server choice: no installation is chosen yet, so none can answer
  'lib/app/server_choice_app.dart',
};

void main() {
  test('only reviewed files read the built-in platform defaults; an installation flag reads the installation', () {
    final readers = <String>{
      for (final f in handWrittenDartFiles('lib'))
        if (f.readAsStringSync().contains('platformFeaturesOnByDefault'))
          f.path,
    };
    expect(
      readers.difference(_reviewed),
      isEmpty,
      reason: 'a flag of the installation reads installationFeatureOnProvider; a business flag reads its workspace',
    );
  });

  test('every reviewed file still reads the built-in defaults (#4746)', () {
    expect(staleEntries(_reviewed, (s) => s.contains('platformFeaturesOnByDefault')), isEmpty);
  });
}
