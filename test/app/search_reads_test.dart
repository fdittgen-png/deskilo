// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A source of the search keeps a list until it has answered: the next word typed shares the reading that is on its way,
// a list that goes on to a second one gets there, and one a source can do without leaves the others standing.
import 'dart:async';

import 'package:deskilo/app/search_reads.dart';
import 'package:deskilo/core/trace/trace_logger.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Each time the server was asked for the customers.
final _asked = <String>[];

/// Done once a test lets the customers arrive.
var _arrival = Completer<void>();

/// A list that is on its way until [_arrival], as one from the server is.
final _customers = FutureProvider.autoDispose<List<String>>((ref) async {
  _asked.add('customers');
  await _arrival.future;
  return const ['Atelier Lumi'];
}, name: 'customers');

/// The words of the papers of these customers.
final _words = FutureProvider.autoDispose<String>((ref) async => 'Quote for', name: 'words');

/// A list that asks for a second one once the first has come.
final _papers = FutureProvider.autoDispose<List<String>>((ref) async {
  final customers = await ref.watch(_customers.future);
  final words = await ref.watch(_words.future);
  return [for (final c in customers) '$words $c'];
}, name: 'papers');

/// A list that cannot be read.
final _broken = FutureProvider.autoDispose<List<String>>(
  (ref) async => throw StateError('the list is out of reach'),
  retry: (_, _) => null,
  name: 'broken',
);

/// Starts a page that listens to nothing and gives what its sources read with.
Future<WidgetRef> _page(WidgetTester tester) async {
  _asked.clear();
  _arrival = Completer<void>();
  late WidgetRef ref;
  await tester.pumpWidget(
    ProviderScope(
      child: Consumer(
        builder: (_, r, _) {
          ref = r;
          return const SizedBox();
        },
      ),
    ),
  );
  return ref;
}

/// A frame passes, in which a list nobody keeps is let go; then the customers arrive.
Future<void> _wait(WidgetTester tester) async {
  await tester.pump();
  if (!_arrival.isCompleted) _arrival.complete();
  await tester.pump();
}

void main() {
  testWidgets('two words typed while a list is on its way ask the server once', (tester) async {
    final ref = await _page(tester);
    final first = searchRead(ref, _customers.future);
    await tester.pump();
    final second = searchRead(ref, _customers.future);
    await _wait(tester);
    expect(await first, const ['Atelier Lumi']);
    expect(await second, const ['Atelier Lumi']);
    expect(_asked, hasLength(1));
  });

  testWidgets('a list that asks for a second one after the first is read to its end', (tester) async {
    final ref = await _page(tester);
    final papers = searchRead(ref, _papers.future);
    await _wait(tester);
    expect(await papers, const ['Quote for Atelier Lumi']);
  });

  testWidgets('once it has answered the list is let go', (tester) async {
    final ref = await _page(tester);
    final customers = searchRead(ref, _customers.future);
    await _wait(tester);
    await customers;
    await _wait(tester);
    expect(ProviderScope.containerOf(tester.element(find.byType(SizedBox))).exists(_customers), isFalse);
  });

  testWidgets('a list a source can do without gives way to the stand-in and leaves a trace', (tester) async {
    final ref = await _page(tester);
    final read = searchReadOr(ref, _broken.future, without: const ['nobody'], trace: 'the list was not read');
    await _wait(tester);
    expect(await read, const ['nobody']);
    expect(TraceLogger.instance.entries.map((e) => e.message), contains(contains('the list was not read')));
  });
}
