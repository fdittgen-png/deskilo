// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A provider that is given a business or a member answers from the server that business lives on. Followed from each such
// provider through everything it watches, none may end at the server the app is signed in to, unless a sentence below says
// why that is right.
import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';

/// Providers whose own work is to choose the server, or to say who is signed in and which business is open: the way ends
/// there.
const _choosesTheServer = {
  'selectedWorkspaceClientProvider',
  'workspaceHostResolverProvider',
  'workspaceContextProvider',
  'personalContextProvider',
  'currentWorkspaceProvider',
  'activeWorkspaceIdProvider',
  'myWorkspacesProvider',
  'authStateProvider',
  'sessionStateProvider',
  'currentAccountIdProvider',
  'businessSourceProvider',
  'openBusinessSourceProvider',
  // takes the id with each question and asks the connected server for the open business there
  'workspaceClockRepositoryProvider',
  // asked with a source; without one they are what is looked for here
  'accountContactRepositoryProvider',
  'messengerRepositoryProvider',
  'accountContactActionsProvider',
  'messengerActionsProvider',
};

/// Those that may end at the own server, each with its reason. A provider that needs one no longer leaves the list; a new one
/// asks the server of its business instead of joining it.
const _mayAskTheOwnServer = {
  'businessClientProvider': 'It takes the own server only for a business that has no connected one.',
  'businessServerProvider': 'It takes the own server only for a business that has no connected one.',
  '_workspaceRepositoryOfProvider': 'It takes the own server only for a business that is not the open one on another server.',
  'calendarRepositoryOfProvider': 'It takes the own server only for a business that is not the open one on another server.',
  'profileRepositoryOfProvider': 'It takes the own server only for a business that is not the open one on another server.',
  'workspaceEmblemOfProvider': 'It takes the own server only for a business that has no connected one.',
  'myMemberOfProvider': 'The open business is answered by its own server before the list of memberships is asked.',
  'settingsSetProvider': 'It hears the memberships only as a sign to read again; the values come from the server of the business.',
  'waitsToBeLetInProvider': 'It hears the memberships only to leave out a call the server would refuse; it asks nobody.',
  'withdrawalPortProvider': 'Without a business it reads what the person bought themselves, which the own server holds.',
  'classDirectoryProvider': 'Without a business it lists the classes the person can find, which the own server holds.',
  'workspaceClockProvider': 'It asks who runs the installation only for a business that has no connected server.',
  'businessDecisionsProvider': 'It counts for the summary of the businesses on the own server only.',
  'houseBirthProvider': 'Houses are kept on the own server only as long as their whole page asks there.',
  'houseWelcomesProvider': 'Houses are kept on the own server only as long as their whole page asks there.',
  'groupSharedWorkspacesProvider': 'Its id is a group of people, which lives with the account of the person.',
};

/// One provider as the source states it: what it is given, what it does and what is said of it.
typedef _Provider = ({String file, String given, String body, String says});

final _generated = RegExp(
  r'^@[Rr]iverpod[^\n]*\n(?:///?[^\n]*\n)*[^\n=;{]*?\b(\w+)\(\s*Ref ref([^(){=]*(?:\{[^}]*\})?\s*)\)\s*(?:async\s*)?(?==>|\{)',
  multiLine: true,
);
final _written = RegExp(r'((?:^///[^\n]*\n)*)^final (_?\w+Provider)\s*=', multiLine: true);
final _aBusiness = RegExp(r'\b(workspace|business|member|space)(Id)?\b');
final _ownServer = RegExp(
  r'\b(personalClient|activeBackend)Provider\b|\b(accountContactRepository|messengerRepository|accountContactActions|messengerActions)Provider\(\)',
);
final _asked = RegExp(r'\b_?\w+Provider\b');

/// The statement that begins at [from]: to its closing brace, or to its semicolon outside all brackets.
String _statement(String text, int from) {
  var depth = 0;
  for (var i = from; i < text.length; i++) {
    final c = text[i];
    if ('([{'.contains(c)) depth++;
    if (')]}'.contains(c) && --depth == 0 && c == '}') return text.substring(from, i + 1);
    if (c == ';' && depth == 0) return text.substring(from, i + 1);
  }
  return text.substring(from);
}

/// Every provider the [sources] (path to text) state, by name.
Map<String, _Provider> _providersOf(Map<String, String> sources) => {
  for (final MapEntry(key: file, value: text) in sources.entries) ...{
    for (final m in _generated.allMatches(text))
      '${m.group(1)}Provider': (file: file, given: m.group(2)!, body: _statement(text, m.end), says: ''),
    for (final m in _written.allMatches(text))
      m.group(2)!: (
        file: file,
        given: RegExp(r'\(ref, (\w+)\)').firstMatch(_statement(text, m.end))?.group(1) ?? '',
        body: _statement(text, m.end),
        says: m.group(1)!,
      ),
  },
};

/// The way from [name] to the own server through what it asks, or null when there is none.
List<String>? _wayHome(String name, Map<String, _Provider> all, Set<String> seen) {
  final provider = all[name];
  if (provider == null || !seen.add(name)) return null;
  if (_ownServer.firstMatch(provider.body) case final end?) return [name, end.group(0)!];
  for (final next in _asked.allMatches(provider.body).map((m) => m.group(0)!)) {
    if (_choosesTheServer.contains(next) || _mayAskTheOwnServer.containsKey(next)) continue;
    if (_wayHome(next, all, seen) case final way?) return [name, ...way];
  }
  return null;
}

/// The ways of all providers of [sources] that are given a business or a member.
Map<String, List<String>> _waysHome(Map<String, String> sources) {
  final all = _providersOf(sources);
  return {
    for (final MapEntry(key: name, value: p) in all.entries)
      if (_aBusiness.hasMatch(p.given) || (p.given == 'id' && RegExp('business|workspace').hasMatch(p.says)))
        name: ?_wayHome(name, all, {}),
  };
}

void main() {
  test('a provider of a business or a member asks the server of the business', () {
    final sources = {
      for (final file in appAndPackageFiles())
        if (!file.path.contains('/demo/')) file.path: file.readAsStringSync(),
    };
    final ways = _waysHome(sources);
    final all = _providersOf(sources);
    expect(all.length, greaterThan(1000), reason: 'the providers are no longer found');
    expect(
      {for (final MapEntry(:key, :value) in ways.entries) if (!_mayAskTheOwnServer.containsKey(key)) '${all[key]!.file}: ${value.join(' > ')}'},
      isEmpty,
      reason: 'Ask businessClientProvider(id), or give the repository the source of businessSourceProvider(id).',
    );
    expect(_mayAskTheOwnServer.keys.where((name) => !ways.containsKey(name)), isEmpty, reason: 'these need no reason any more');
  });

  test('the pages of a business write its messages on the server of the business', () {
    final ownSource = RegExp(r"\b(messenger|accountContact)(Actions|Repository)Provider\(\)|source: ''");
    expect(
      [
        for (final file in handWrittenDartFiles('lib/features/workspace/presentation'))
          for (final (i, line) in file.readAsLinesSync().indexed)
            if (ownSource.hasMatch(line)) '${file.path}:${i + 1}',
      ],
      isEmpty,
      reason: 'Give the source of openBusinessSourceProvider.',
    );
  });

  test('the way is found through a repository and through an empty source', () {
    const file = '''
final homeRepositoryProvider = Provider((ref) => Home(ref.watch(personalClientProvider)));
@riverpod
Future<int> pages(Ref ref, String workspace) =>
    ref.watch(homeRepositoryProvider).pages(workspace);
@riverpod
Future<int> letters(Ref ref, String member) => ref.watch(messengerRepositoryProvider()).letters(member);
@riverpod
Future<int> right(Ref ref, String workspace) =>
    ref.watch(messengerRepositoryProvider(source: ref.watch(businessSourceProvider(workspace)))).letters(workspace);
''';
    expect(_waysHome({'a.dart': file}).keys, unorderedEquals(['pagesProvider', 'lettersProvider']));
  });
}
