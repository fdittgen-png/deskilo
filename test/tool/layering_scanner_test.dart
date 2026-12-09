// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1449 A2 — one scanner for the document and the lint, insensitive to
// formatting and blind to comments and string examples.
import 'package:flutter_test/flutter_test.dart';

import '../../tool/layering/analysis.dart';

bool _reads(String source) => repositoryUse.hasMatch(withoutComments(source));

void main() {
  test('a one-line access counts', () {
    expect(_reads('ref.read(moneyRepositoryProvider).x();'), isTrue);
    expect(_reads('ref.watch(moneyRepositoryProvider)'), isTrue);
  });

  test('the formatter\'s multiline shapes count the same', () {
    expect(_reads('await ref\n    .read(moneyRepositoryProvider)\n    .x();'), isTrue);
    expect(_reads('ref.read(\n  workspaceRepositoryProvider,\n)'), isTrue);
    expect(_reads('ref .watch ( fooRepositoryProvider )'), isTrue);
  });

  test('comments and strings that quote an access do not count', () {
    expect(_reads('// ref.read(moneyRepositoryProvider)'), isFalse);
    expect(_reads('/* ref\n .read(moneyRepositoryProvider) */ x();'), isFalse);
    expect(_reads("final example = 'ref.read(moneyRepositoryProvider)';"), isFalse);
    expect(_reads('final s = """\nref.read(moneyRepositoryProvider)\n""";'), isFalse);
    expect(_reads("final url = 'https://x'; ref.read(aRepositoryProvider);"), isTrue,
        reason: 'a // inside a string is not a comment');
  });

  test('a command provider or a longer name is not a repository read', () {
    expect(_reads('ref.read(expensesProvider)'), isFalse);
    expect(_reads('ref.read(moneyRepositoryProviderX)'), isFalse);
    expect(_reads('myref.read(moneyRepositoryProvider)'), isFalse);
  });

  group('the feature pair measure (#4746)', () {
    Map<String, int> measure(Map<String, String> files) =>
        crossFeatureDirectives([for (final e in files.entries) (path: e.key, source: e.value)]);

    test('an import of another feature counts toward the pair', () {
      expect(measure({'lib/features/money/a.dart': "import '../workspace/b.dart';"}), {'money -> workspace': 1});
    });

    test('a file re-exporting another feature counts toward the pair, as an import would', () {
      expect(
        measure({
          'lib/features/money/providers/seam.dart': "export '../../workspace/domain/member.dart';\n"
              "export 'package:deskilo/features/workspace/providers/workspace_providers.dart';",
          'lib/features/money/providers/a.dart': "import 'seam.dart';",
        }),
        {'money -> workspace': 2},
      );
    });

    test('a directive inside the same feature, or outside lib/features, is no pair', () {
      expect(
        measure({
          'lib/features/money/a.dart': "export 'b.dart';\nimport '../money/c.dart';",
          'lib/core/x.dart': "export '../features/money/a.dart';",
        }),
        isEmpty,
      );
    });
  });

  group('every directive check counts exports (#4746)', () {
    test('a core file re-exporting a feature counts toward its area, as an import does', () {
      expect(
        coreToFeatureDirectives([
          (path: 'lib/core/ui/a.dart', source: "import '../../features/money/domain/x.dart';"),
          (path: 'lib/core/ui/b.dart', source: "export 'package:deskilo/features/plan/domain/y.dart';"),
          (path: 'lib/core/demo/c.dart', source: "export '../../features/money/domain/x.dart';"),
        ]),
        {'core/ui': 2},
      );
    });

    test('a presentation file exporting a data file is a violation, as importing one is', () {
      expect(
        presentationDataDirectives([
          (path: 'lib/features/money/presentation/a.dart', source: "import '../domain/x.dart';\nexport '../data/repo.dart';"),
          (path: 'lib/features/money/providers/b.dart', source: "export '../data/repo.dart';"),
        ]),
        ["lib/features/money/presentation/a.dart:2: export '../data/repo.dart';"],
      );
    });
  });
}
