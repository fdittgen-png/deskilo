// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5148 — a routed page with fields and a Save asks before it is left with
// an edit not yet saved (`UnsavedChangesGuard`, and `LeaveGuards.mayLeave` on
// its route), or keeps its work another way: a `TaskSession`, a
// `LongTaskPage`, a form sheet that asks for itself.
//
// A routed page is a presentation file of `lib/features` that the route
// files (`lib/app/routes`, `router.dart`) import. It has fields when it holds
// a `TextEditingController` (or a `FormControllers` bundle) and a Save when it names one. The pages found
// without any of the four are listed below, each with why it may stay so;
// the list only shrinks, and a new page outside it fails.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';

/// The pages left without a leave question, and why. Only falls.
const _left = <String, String>{
  'lib/features/directory/presentation/setup_public_page_step.dart':
      'a setup step: what is typed and not saved is kept as the step\'s draft on the server (#2869)',
  'lib/features/money/presentation/widgets/setup_legal_identity_step.dart':
      'a setup step: what is typed and not saved is kept as the step\'s draft on the server (#2869)',
  'lib/features/editor/presentation/screens/editor_screen.dart':
      'the floor plan saves each change at once; its two Saves belong to dialogs (a name, a level\'s price) with Cancel',
  'lib/features/profile/presentation/screens/settings_screen.dart':
      'each setting is changed at once; the one Save belongs to the status dialog, which has Cancel',
  'lib/features/workspace/presentation/screens/workspace_code_screen.dart':
      'the code is typed in a dialog with Cancel and Save; the page itself has no field',
  'lib/features/workspace/presentation/screens/colours_screen.dart':
      'one colour, shown at once in both themes; named "possibly real" in #5148 and left out of its four',
  'lib/features/profile/presentation/screens/new_instance_screen.dart':
      'a token and a name pasted to create an installation, each step retried on its own; nothing drafted',
  'lib/features/workspace/presentation/screens/onboarding_screen.dart':
      'a workspace being created keeps its draft and request id and resumes it (#1636)',
  'lib/features/money/presentation/widgets/expense_repartition_sheet.dart':
      'the one-expense split: a PageSpec route takes no onExit yet; #5242',
};

final _import = RegExp(r'''^import\s+'(\.\./[^']+\.dart)'(?:\s+(?:as|show|hide)[^;]*)?;''', multiLine: true);
final _fields = RegExp(r'\bTextEditingController\b|\bFormControllers\(');
final _save = RegExp(r'\b_save\b|\bonSave\b|saveButtonLabel|\bcommonSave\b|\bonFinish\b');
final _kept = RegExp(r'\bUnsavedChangesGuard\b|\bTaskSession\b|\bLongTaskPage\b|\bAppFormSheet\b|\bshowAppFormSheet\b');

/// The feature pages the route files of lib/app import, by repository path.
Set<String> routedFiles() {
  final out = <String>{};
  final root = Directory.current.absolute.uri;
  for (final f in [...handWrittenDartFiles('lib/app/routes'), File('lib/app/router.dart')]) {
    final dir = f.absolute.parent.uri;
    for (final m in _import.allMatches(f.readAsStringSync())) {
      final target = dir.resolve(m.group(1)!).path;
      final repo = target.startsWith(root.path) ? target.substring(root.path.length) : target;
      if (repo.startsWith('lib/features/') && repo.contains('/presentation/')) out.add(repo);
    }
  }
  return out;
}

/// Whether [source] is an editor that does not ask before it is left.
bool unguardedEditor(String source) =>
    _fields.hasMatch(source) && _save.hasMatch(source) && !_kept.hasMatch(source);

void main() {
  test('the shapes: an editor without a guard is found, a guarded one is not', () {
    const editor = 'final _name = TextEditingController();\nFuture<void> _save() async {}';
    expect(unguardedEditor('final _t = TextEditingController();\nWizardScaffold(onFinish: _book)'), isTrue,
        reason: 'a wizard ends in its own save');
    expect(unguardedEditor(editor), isTrue);
    expect(unguardedEditor('$editor\nreturn UnsavedChangesGuard(isDirty: () => true, child: x);'), isFalse);
    expect(unguardedEditor('$editor\nawait showAppFormSheet(context, sheet);'), isFalse);
    expect(unguardedEditor('final _q = TextEditingController(); // a search field'), isFalse,
        reason: 'a field without a Save holds no work to lose');
  });

  test('routed editors ask before they are left, or are listed with their reason (#5148)', () {
    final routed = routedFiles();
    expect(routed, isNotEmpty, reason: 'the route files import their pages');
    final found = {
      for (final path in routed)
        if (File(path).existsSync() && unguardedEditor(File(path).readAsStringSync())) path,
    };
    expect(found.difference(_left.keys.toSet()), isEmpty,
        reason: 'a routed page with fields and a Save leaves without asking: wrap it in UnsavedChangesGuard and give its '
            'route `onExit: (_, _) => LeaveGuards.mayLeave()` (money_routes.dart /legal-identity is the model).');
    expect(_left.keys.toSet().difference(found), isEmpty,
        reason: 'a listed page now asks, or is gone: take it off the list (it only shrinks).');
    for (final e in _left.entries) {
      expect(e.value.trim(), isNotEmpty, reason: '${e.key} needs its reason');
    }
  });
}
