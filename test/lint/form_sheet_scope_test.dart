// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4910 -- a form sheet reads and saves through its own scope, never through
// the page that opened it.
//
// The page under an open task may be built again while the task is open (a
// window that changes size). A sheet whose builder, `validate` or `onSubmit`
// closed over that page's `ref` then fails at its next read: "Looking up a
// deactivated widget's ancestor is unsafe", the panel a broken part, the save
// lost with what was typed. `showScopedFormSheet` hands the sheet a ref of its
// own (lib/core/ui/scoped_form_sheet.dart).
//
// What is counted: each use of the name `ref` (strings and comments left out)
// in the arguments of a `showAppFormSheet(` call, or of an `AppFormSheet(`
// that is not the body of a widget's own `build` (there the ref is the
// widget's, which lives in the task). The arguments of a `showScopedFormSheet(`
// call are not counted: their `ref` is the sheet's; nor is a closure that names
// its own `ref` (a `Consumer` inside the sheet). The number only falls.
//
// #4943 -- the same holds for the page's `context`, counted apart in the same
// pass: each use of the name `context` in a closure (the builder, `validate`,
// `onSubmit`, the function given to `showScopedFormSheet`) of those calls --
// what runs after the sheet opened. Not counted: an argument read while the
// sheet is made (its labels), the `context` a sheet is opened from, a closure
// that names its own `context` (the builder's), `context.mounted` alone, a
// named argument's label, and a value read into a local before the sheet
// opened. In a scoped sheet `ref.context` is the sheet's own, live context.
//
// The third count is for a class that keeps the page: no widget and no state, it
// holds a `WidgetRef`, a `BuildContext` or a page's state in a field and goes
// through it while a form, task or dialog it opened is open, or hands the task a
// method that does (`onSubmit: submit`). What a class filled by the open sheet
// (`late WidgetRef`) or made by the open task keeps is the task's own.
import 'package:flutter_test/flutter_test.dart';

import 'form_sheet_scan.dart';
import 'lint_sources.dart';

/// Measured 2026-12-11 on fix/4910-sheet-scope: 42 before #4910 moved 33 sheets
/// to their own scope (26 `showScopedFormSheet`, 7 the app's container), 0 after.
const int _pageRefCeiling = 0;

/// Measured 2026-12-11 on fix/4943-sheet-context: 43 before, 1 after. The Me
/// meeting form saves through its own scope since 2026-12-12 and the business
/// rental (#4994) was repaired: 0 since 2026-12-12.
const int _pageContextCeiling = 0;

/// The classes that go through the page they keep while their task is open, each
/// with the reason it stays: none.
const _keepsThePage = <String, String>{};

final _scoped = RegExp(r'\bshowScopedFormSheet\s*\(');
final _anyCall = RegExp(
  r'\b(showAppFormSheet|AppFormSheet|showScopedFormSheet)\s*(<[^(]*>)?\s*\(',
);
final _build = RegExp(r'\bWidget\s+build\s*\([^)]*\)\s*\{');
final _ref = RegExp(r'(?<![\w.$])ref\b');

/// A closure that declares its own `ref` or `context`.
final _ownRef = ownClosure('ref');
final _ownContext = ownClosure('context');

/// A page `context` used for more than asking whether it is still mounted; a
/// named argument's label (`context: ctx`) is no use of it.
final _context = RegExp(
  r'(?<![\w.$])(?<![(,]\s*)context\b(?!\s*\.\s*mounted\b)|'
  r'(?<=[(,]\s*)context\b(?!\s*(\.\s*mounted\b|:))',
);

/// The form sheets of [source]: a page's `ref` and a page's `context` used in
/// them (#4910, #4943).
({int refs, int contexts}) pageScopeInSheets(String source) {
  final code = codeOnly(source);
  final scoped = [
    for (final m in _scoped.allMatches(code)) (m.end - 1, closeOf(code, m.end - 1)),
  ];
  final builds = [
    for (final m in _build.allMatches(code)) (m.end - 1, closeOf(code, m.end - 1)),
  ];
  final seen = <(int, int)>[];
  bool inside(List<(int, int)> regions, int at) =>
      regions.any((r) => r.$1 <= at && at < r.$2);
  var refs = 0;
  var contexts = 0;
  for (final m in _anyCall.allMatches(code)) {
    if (inside(seen, m.start)) continue;
    if (m.group(1) == 'AppFormSheet' && inside(builds, m.start)) continue;
    final open = m.end - 1;
    final end = closeOf(code, open);
    final region = code.substring(open, end);
    seen.add((open, end));
    if (m.group(1) != 'showScopedFormSheet' && !inside(scoped, m.start)) {
      refs += _ref.allMatches(withoutOwn(region, _ownRef)).length;
    }
    final body = m.group(1) == 'AppFormSheet' ? region : withoutOpener(region);
    contexts += inClosures(withoutOwn(body, _ownContext), _context);
  }
  return (refs: refs, contexts: contexts);
}

/// The uses of a page's `ref` in the form sheets of [source].
int pageRefsInSheets(String source) => pageScopeInSheets(source).refs;

/// The uses of a page's `context` in the form sheets of [source].
int pageContextsInSheets(String source) => pageScopeInSheets(source).contexts;

/// Every hand-written file outside the kit, counted once: path -> both counts.
Map<String, ({int refs, int contexts})> _scan() => {
  for (final f in handWrittenDartFiles('lib'))
    if (!f.path.startsWith('lib/core/ui/'))
      if (pageScopeInSheets(f.readAsStringSync()) case final n
          when n.refs + n.contexts > 0)
        f.path: n,
};

void main() {
  final found = _scan();

  void holds(String what, int ceiling, int Function(({int refs, int contexts})) of, String fix) {
    final sites = {for (final e in found.entries) if (of(e.value) > 0) e.key: of(e.value)};
    final count = sites.values.fold(0, (a, b) => a + b);
    expect(count, lessThanOrEqualTo(ceiling),
        reason: '$what grew to $count (ceiling $ceiling): $sites. $fix');
    expect(count, ceiling,
        reason: '$what fell to $count -- lower the ceiling to $count in this commit.');
  }

  test('#4910 form sheets never read through the page that opened them', () {
    holds('A page ref in a form sheet', _pageRefCeiling, (n) => n.refs,
        'Open the sheet with showScopedFormSheet and read through the ref it '
        'hands the sheet.');
  });

  test('#4943 form sheets never act through the page context that opened them', () {
    holds('A page context in a form sheet', _pageContextCeiling, (n) => n.contexts,
        'Read formats and strings into a local before the sheet opens; show, '
        'navigate and guard through the sheet\'s own context.');
  });

  test('a class that keeps the page does not go through it while its task is open', () {
    final found = openTasksThroughThePage({
      for (final f in handWrittenDartFiles('lib'))
        if (!f.path.startsWith('lib/core/ui/')) f.path: f.readAsStringSync(),
    });
    expect({for (final e in found.entries) if (!_keepsThePage.containsKey(e.key)) e.key: e.value}, isEmpty,
        reason: 'Open a form with showScopedFormSheet and keep the ref it hands out; give a task or a dialog a '
            'widget of its own that holds the ref, or read the value into a local before it opens.');
    expect(_keepsThePage.keys.where((k) => !found.containsKey(k)), isEmpty,
        reason: 'Repaired: take its line out in this commit.');
  });

  test('the count sees the credit note sheet that kept its page, and not the repaired one', () {
    // The sheet as it was: both steps read and saved through the page's ref.
    const kept = '''
      class CreditNoteSheet {
        CreditNoteSheet(this.context, this.ref, this.invoice) : l10n = context.l10n;
        final BuildContext context;
        final WidgetRef ref;
        CreditNoteIssuance get _issuance => ref.read(creditNoteIssuanceProvider);
        Future<bool> _open(AppFormSheet step) => showAppFormSheet(context, step);
        Future<bool> show() => _open(
          AppFormSheet(title: l10n.title, onSubmit: () => _whileAsking(submit), builder: _buildCheck),
        );
        Future<String?> submit() async => _arrive(await _issuance.issue(invoice));
        String? _arrive(Object outcome) => null;
        List<Widget> _buildCheck(BuildContext context, VoidCallback refresh) => [Text(context.l10n.title)];
      }
    ''';
    const repaired = '''
      class CreditNoteSheet {
        CreditNoteSheet(BuildContext context, WidgetRef ref, this.invoice)
          : l10n = context.l10n,
            _navigator = Navigator.of(context, rootNavigator: true);
        final NavigatorState _navigator;
        late WidgetRef _step;
        CreditNoteIssuance get _issuance => _step.read(creditNoteIssuanceProvider);
        Future<bool> _open(AppFormSheet step) => showScopedFormSheet(_navigator.context, (ref) {
          _step = ref;
          return step;
        });
        Future<bool> show() => _open(AppFormSheet(title: l10n.title, onSubmit: submit, builder: _buildCheck));
        Future<String?> submit() async => _arrive(await _issuance.issue(invoice));
      }
    ''';
    expect(openTasksThroughThePage({'a.dart': kept}), {
      'a.dart CreditNoteSheet': ['AppFormSheet: submit'],
    });
    expect(openTasksThroughThePage({'a.dart': repaired}), isEmpty);
  });

  test('the count sees a page kept as _ref, in a record, in a state and in another such object', () {
    String flow(String fields, String use) => '''
      class Flow {
        $fields
        Future<void> ask(BuildContext page) => showAppDialog<void>(
          context: page,
          builder: (_) => AskDialog(onSave: () => $use),
        );
      }
    ''';
    int uses(Map<String, String> sources) =>
        openTasksThroughThePage(sources).values.fold(0, (n, u) => n + u.length);
    expect(uses({'a.dart': flow('Flow(this._ref); final WidgetRef _ref;', '_ref.read(p).save()')}), 1);
    expect(uses({'a.dart': flow('Flow(this.at);\n final ({WidgetRef ref, String id}) at;', 'at.ref.read(p).save()')}), 1);
    expect(uses({'a.dart': flow('Flow(this._page);\n final State _page;', '_page.context.push(there)')}), 1);
    const scope = 'class Scope {\n Scope(this.ref);\n final WidgetRef ref;\n}';
    expect(uses({'s.dart': scope, 'a.dart': flow('Flow(this.at);\n final Scope at;', 'at.save()')}), 1);
    const function = '''
      Future<void> open(BuildContext context, Scope scope) => showAppSheet<void>(
        context: context,
        builder: (context) => AskSheet(names: scope.names),
      );
    ''';
    expect(uses({'s.dart': scope, 'a.dart': function}), 1);
  });

  test('the count leaves out what is read before, what runs after, and an object the open task made', () {
    const before = '''
      class Flow {
        Flow(this.context, this.ref);
        final BuildContext context;
        final WidgetRef ref;
        Future<void> ask() async {
          final name = ref.read(p).name;
          final go = await showAppDialog<bool>(
            context: context,
            builder: (context) => Consumer(builder: (context, ref, _) => Text(ref.watch(q) + name)),
          );
          if (go == true && context.mounted) await ref.read(p).save();
        }
      }
    ''';
    const made = '''
      Future<void> open(BuildContext context) =>
          showAppSheet<void>(context: context, builder: (_) => const PlaceSheet());
      class PlaceSheet extends ConsumerStatefulWidget {}
      class PlaceSheetState extends ConsumerState<PlaceSheet> {
        Booking get _booking => Booking(context, ref);
      }
    ''';
    const booking = '''
      class Booking {
        Booking(this.context, this.ref);
        final BuildContext context;
        final WidgetRef ref;
        Future<void> ask() => showAppDialog<void>(context: context, builder: (_) => Ask(onSave: () => ref.read(p)));
      }
    ''';
    expect(openTasksThroughThePage({'a.dart': before}), isEmpty);
    expect(openTasksThroughThePage({'a.dart': booking, 'b.dart': made}), isEmpty);
    expect(openTasksThroughThePage({'a.dart': booking, 'b.dart': 'void f() => Booking(c, r).ask();'}), hasLength(1));
  });

  test('#4910 the count sees a page ref and not the sheet\'s own', () {
    const page = '''
      void open(BuildContext context, WidgetRef ref) => showAppFormSheet(
        context,
        AppFormSheet(onSubmit: () => ref.read(p).save(), builder: (c, r) => []),
      );
    ''';
    const scoped = '''
      void open(BuildContext context, WidgetRef ref) => showScopedFormSheet(
        context,
        (ref) => AppFormSheet(onSubmit: () => ref.read(p).save(), builder: (c, r) => []),
      );
    ''';
    const ownBuild = '''
      class S extends ConsumerWidget {
        @override
        Widget build(BuildContext context, WidgetRef ref) {
          return AppFormSheet(onSubmit: () => ref.read(p).save(), title: 'ref.');
        }
      }
    ''';
    const inner = '''
      void open(BuildContext context, WidgetRef ref) => showAppFormSheet(
        context,
        AppFormSheet(
          onSubmit: () => ref.read(p).save(),
          builder: (c, r) => [Consumer(builder: (context, ref, _) => Text(ref.watch(q)))],
        ),
      );
    ''';
    expect(pageRefsInSheets(page), 1);
    expect(pageRefsInSheets(scoped), 0);
    expect(pageRefsInSheets(ownBuild), 0);
    expect(pageRefsInSheets(inner), 1);
  });

  test('#4943 the count sees a page context and not the sheet\'s own', () {
    const page = '''
      void open(BuildContext context) => showAppFormSheet(
        context,
        AppFormSheet(
          submitLabel: MaterialLocalizations.of(context).saveButtonLabel,
          validate: () => {if (appFormatOf(context).parseMinor(t) == null) 'a': 'b'},
          onSubmit: () => runGuarded(context, action: save),
          builder: (c, r) => [],
        ),
      );
    ''';
    const scoped = '''
      void open(BuildContext context, WidgetRef ref) => showScopedFormSheet(
        context,
        (ref) => AppFormSheet(
          submitLabel: MaterialLocalizations.of(context).saveButtonLabel,
          onSubmit: () => runGuarded(ref.context, action: save),
          builder: (context, refresh) => [Text(appFormatOf(context).locale)],
        ),
      );
    ''';
    const captured = '''
      Future<void> open(BuildContext context) async {
        final format = appFormatOf(context);
        await showAppFormSheet(
          context,
          AppFormSheet(
            onSubmit: () async => context.mounted ? null : format.locale,
            builder: (c, r) => [DatePicker(context: c)],
          ),
        );
      }
    ''';
    expect(pageContextsInSheets(page), 2, reason: 'validate and onSubmit; the label is read at opening');
    expect(pageContextsInSheets(scoped), 1, reason: 'the label read in the sheet function');
    expect(pageContextsInSheets(captured), 0);
    expect(pageRefsInSheets(scoped), 0, reason: 'ref.context is the sheet\'s');
  });
}
