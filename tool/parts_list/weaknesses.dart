// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5874 -- what the public database of weaknesses (osv.dev) knows about the parts, and which of it is news.
//
// Three things are kept apart: an entry, no entry, and "not asked". An answer that does not come, that is cut short or that
// cannot be read is "not asked" for all, and so is a part the database has no kind for: it is never "nothing found".
import 'dart:convert';
import 'dart:io';

import 'locks.dart';

/// Sends [body] to [address] and gives the text of the answer; anything but an answer is an exception.
typedef Send = Future<String> Function(Uri address, String body);

/// Sends a question of [ask] over the network: three attempts, for a database that is out of breath for a moment.
Future<String> sendPatiently(
  Uri address,
  String body, {
  Duration limit = const Duration(seconds: 60),
  Duration pause = const Duration(seconds: 15),
}) async {
  for (var attempt = 1; ; attempt++) {
    final client = HttpClient();
    try {
      return await _send(client, address, body).timeout(limit);
    } on Exception catch (e) {
      if (attempt == 3) throw NotAsked('$e');
    } finally {
      // an attempt that was given up is closed as well: its open connection would keep the program from ending
      client.close(force: true);
    }
    await Future<void>.delayed(pause * attempt);
  }
}

Future<String> _send(HttpClient client, Uri address, String body) async {
  final request = await client.postUrl(address)
    ..headers.contentType = ContentType.json
    ..write(body);
  final response = await request.close(),
      text = await utf8.decodeStream(response);
  return response.statusCode == HttpStatus.ok
      ? text
      : throw HttpException('answer ${response.statusCode}');
}

/// The database did not answer, or not all of it.
class NotAsked implements Exception {
  const NotAsked(this.why);

  final String why;

  @override
  String toString() => 'not asked: $why';
}

/// The entry [id] of the database, about the package [name] in [version].
class Entry {
  const Entry(this.id, this.name, this.version, this.locks);

  final String id;
  final String name;
  final String version;

  /// The lock files that name this version.
  final Set<String> locks;
}

/// Why nobody can ask the database about a part of [kind], or null where it can be asked.
String? cannotAsk(PartKind kind) => switch (kind) {
  PartKind.pub || PartKind.npm => null,
  PartKind.own => 'packages of this repository',
  PartKind.sdk => 'Flutter itself: its versions are announced at flutter.dev',
  PartKind.jsr => 'packages of jsr.io, which only the tests of the server functions use: the database has no kind for them',
  PartKind.firmware =>
    'parts of the firmware: the database names only some of their versions, so its silence would say nothing. The maker '
        'publishes them at github.com/espressif/esp-idf/security/advisories',
};

const _ecosystems = {PartKind.pub: 'Pub', PartKind.npm: 'npm'};
final _batch = Uri.parse('https://api.osv.dev/v1/querybatch');

/// The database takes a thousand questions at once.
const _most = 500;

/// Every entry the database has about [parts], by the package and its version.
Future<List<Entry>> askAbout(Iterable<Part> parts, Send send) async {
  final asked = <(String, String, String), Set<String>>{};
  for (final part in parts) {
    if (_ecosystems[part.kind] case final kind?) {
      (asked[(kind, part.name, part.version)] ??= {}).add(part.lock);
    }
  }
  final entries = <Entry>[],
      waiting = [
        for (final question in asked.keys) (question, page: null as String?),
      ];
  while (waiting.isNotEmpty) {
    final now = waiting.take(_most).toList();
    waiting.removeRange(0, now.length);
    final results = _resultsOf(
      await send(
        _batch,
        jsonEncode({
          'queries': [
            for (final ((kind, name, version), :page) in now)
              {
                'package': {'ecosystem': kind, 'name': name},
                'version': version,
                'page_token': ?page,
              },
          ],
        }),
      ),
    );
    if (results.length != now.length) {
      throw NotAsked('${now.length} questions, ${results.length} answers');
    }
    for (final (i, result) in results.indexed) {
      final question = now[i].$1;
      for (final id in result.ids) {
        entries.add(Entry(id, question.$2, question.$3, asked[question]!));
      }
      if (result.next case final page?) waiting.add((question, page: page));
    }
  }
  return entries
    ..sort((a, b) => '${a.name} ${a.id}'.compareTo('${b.name} ${b.id}'));
}

List<({List<String> ids, String? next})> _resultsOf(String answer) {
  try {
    return [
      for (final result
          in (jsonDecode(answer) as Map<String, Object?>)['results']!
              as List<Object?>)
        if (result! as Map<String, Object?> case final result)
          (
            ids: [
              for (final entry in result['vulns'] as List<Object?>? ?? const [])
                (entry! as Map<String, Object?>)['id']! as String,
            ],
            next: result['next_page_token'] as String?,
          ),
    ];
    // An answer of another form is no answer. handled: the caller says "not asked".
  } on Object {
    throw const NotAsked('the answer cannot be read');
  }
}

/// An entry that does not concern DesKilo, with the reason and the day somebody looks again.
class SetAside {
  const SetAside(this.id, this.name, this.reason, this.lookAgain);

  final String id;
  final String name;
  final String reason;

  /// The first day the entry is news once more, as `2027-06-30`.
  final String lookAgain;
}

/// Reads the list of [SetAside]. An entry without a reason, or set aside for more than a year, is refused.
List<SetAside> readSetAside(String json) {
  if (jsonDecode(json) case {'set_aside': final List<Object?> entries}) {
    return entries.map(_setAsideOf).toList();
  }
  throw const FormatException('$setAsidePath: no list "set_aside"');
}

SetAside _setAsideOf(Object? entry) {
  if (entry
      case {
        'id': final String id,
        'part': final String name,
        'reason': final String reason,
        'since': final String since,
        'look_again': final String day,
      }
      when reason.trim().isNotEmpty && _withinAYear(since, day)) {
    return SetAside(id, name, reason, day);
  }
  throw FormatException(
    '$setAsidePath: needs id, part, reason, since, and look_again within a year of it: $entry',
  );
}

bool _withinAYear(String since, String until) {
  final (from, to) = (_day(since), _day(until));
  return from != null &&
      to != null &&
      to.isAfter(from) &&
      to.difference(from).inDays <= 366;
}

/// The day [text] names, written as `2027-06-30`, or null where there is no such day.
DateTime? _day(String text) => switch (DateTime.tryParse('${text}T00:00:00Z')) {
  final day? when day.toIso8601String().startsWith('${text}T') => day,
  _ => null,
};

/// How an entry stands today.
enum Standing { news, told, aside }

/// [entries] with their standing on [today]: set aside until its day, told once, and news otherwise. [told] is the text of
/// every issue this check ever wrote.
List<({Entry entry, Standing standing, Set<String> marks, String? why})>
standingOf(
  Iterable<Entry> entries, {
  required List<SetAside> aside,
  required String told,
  required DateTime today,
}) {
  final day = today.toIso8601String().substring(0, 10);
  final before = {
    for (final m in RegExp(
      r'<!-- told:((?: [0-9a-f]{16})+) -->',
    ).allMatches(told))
      ...m[1]!.trim().split(' '),
  };
  return [
    for (final entry in entries)
      () {
        final put = aside
            .where((a) => a.id == entry.id && a.name == entry.name)
            .firstOrNull;
        if (put != null && day.compareTo(put.lookAgain) < 0) {
          final why = '${put.reason} Looked at again on ${put.lookAgain}.';
          return (
            entry: entry,
            standing: Standing.aside,
            marks: const <String>{},
            why: why,
          );
        }
        // A day that has come has a mark of its own: the entry is news once more, and once only. The plain mark stands beside
        // it, so that taking the entry out of the list of what is set aside does not make it news a third time.
        final about = '${entry.id} ${entry.name} ${entry.version}',
            plain = _markOf(about),
            now = put == null ? plain : _markOf('$about ${put.lookAgain}');
        return (
          entry: entry,
          standing: before.contains(now) ? Standing.told : Standing.news,
          marks: {plain, now},
          why: null,
        );
      }(),
  ];
}

/// Sixteen digits that stand for [text] (FNV-1a): enough to know an entry again, and nothing a reader of the issue sees.
String _markOf(String text) {
  var hash = BigInt.parse('cbf29ce484222325', radix: 16);
  final prime = BigInt.parse('100000001b3', radix: 16),
      bits = (BigInt.one << 64) - BigInt.one;
  for (final byte in utf8.encode(text)) {
    hash = ((hash ^ BigInt.from(byte)) * prime) & bits;
  }
  return hash.toRadixString(16).padLeft(16, '0');
}

/// The text of the issue about the news: that there is something to read, and where. The entries stand on the run's page.
String issueOf(Iterable<String> marks, {required String run}) =>
    '''
An entry to read: $run

What to do with it stands in `SECURITY.md`, "Known weaknesses of parts".

<!-- told: ${marks.join(' ')} -->
''';

/// The exit code of a day on which the database was not asked.
const notAsked = 2;

/// What the page of the run says on such a day.
String notAskedPage(String why) =>
    '## Known weaknesses of parts\n\n**Not asked** today: $why. This says nothing about the parts.\n';

/// One day's question about [parts]: writes the page of the run to [page] and, where something is new, the text of the issue
/// to [news]. The answer is the exit code: 0, or [notAsked].
Future<int> ask(
  List<Part> parts, {
  required List<SetAside> aside,
  required String told,
  required String run,
  required DateTime today,
  required Send send,
  required StringSink page,
  required void Function(String issue) news,
}) async {
  final List<Entry> entries;
  try {
    entries = await askAbout(parts, send);
  } on NotAsked catch (e) {
    page.write(notAskedPage(e.why));
    return notAsked;
  }
  final standing = standingOf(entries, aside: aside, told: told, today: today);
  page.write(pageOf(parts, standing));
  final marks = {
    for (final entry in standing)
      if (entry.standing == Standing.news) ...entry.marks,
  };
  if (marks.isNotEmpty) news(issueOf(marks, run: run));
  return 0;
}

/// Where the entries that do not concern DesKilo stand.
const setAsidePath = 'docs/security/parts_set_aside.json';

/// How many parts each lock file names, as a table for the page of the run.
String countsOf(List<Part> parts) {
  final rows = [
    for (final MapEntry(key: path, value: lock) in shippedLocks.entries)
      '| ${lock.what} | `$path` | ${parts.where((p) => p.lock == path).length} |',
  ];
  return '## Parts\n\n| Of | Lock file | Parts |\n| --- | --- | ---: |\n${rows.join('\n')}\n| all | | ${parts.length} |\n';
}

/// What the page of the run says: the entries with their standing, and what nobody could ask.
String pageOf(
  List<Part> parts,
  List<({Entry entry, Standing standing, Set<String> marks, String? why})>
  entries,
) {
  final page = StringBuffer(countsOf(parts))
    ..writeln('\n## Known weaknesses of parts\n');
  if (entries.isEmpty) {
    page.writeln(
      'The database has no entry about the parts it was asked about.',
    );
  } else {
    page.writeln(
      '| Part | Version | In | Entry | |\n| --- | --- | --- | --- | --- |',
    );
    for (final (:entry, :standing, marks: _, :why) in entries) {
      final says = switch (standing) {
        Standing.news => '**new**',
        Standing.told => 'told before',
        Standing.aside => 'set aside: $why',
      };
      final where = [for (final lock in entry.locks) shippedLocks[lock]!.what];
      page.writeln(
        '| ${entry.name} | ${entry.version} | ${where.join(', ')} '
        '| [${entry.id}](https://osv.dev/vulnerability/${entry.id}) | $says |',
      );
    }
  }
  page.writeln(
    '\nNot asked, because the database cannot tell:\n\n| Parts | |\n| ---: | --- |',
  );
  for (final kind in PartKind.values) {
    final count = {
      for (final p in parts)
        if (p.kind == kind) '${p.name} ${p.version}',
    }.length;
    if (cannotAsk(kind) case final why? when count > 0) {
      page.writeln('| $count | $why |');
    }
  }
  page.writeln(
    '\nIn no lock file, so neither listed nor asked about: $noLock.',
  );
  return '$page';
}
