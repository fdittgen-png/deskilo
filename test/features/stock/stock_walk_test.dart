// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4401 -- the one stock walk: it reads the first page, then each page from the cursor the last gave; a failed
// page keeps the rows shown and asks the same cursor again; the first page stays readable for what the read says as
// a whole; a reload starts again. On hand, the movements, the registry and the goods of a document all walk this.
import 'dart:async';

import 'package:deskilo/features/stock/application/stock_walk.dart';
import 'package:deskilo/features/stock/domain/stock_page.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Three pages of two numbers; [failAt] makes the page after that cursor fail once.
class _Pages {
  final asked = <StockCursor?>[];
  int? failAt;

  /// What another person changed: it is added to every number.
  int added = 0;

  /// Holds the answers back while it is set.
  Completer<void>? hold;

  Future<StockPage<int>> read(StockCursor? after) async {
    asked.add(after);
    await hold?.future;
    final from = (after?['n'] as int?) ?? 0;
    if (failAt == from) {
      failAt = null;
      throw StateError('the page could not be read');
    }
    final rows = [from + added, from + added + 1];
    final complete = from + 2 >= 6;
    return StockPage(
      rows: rows,
      complete: complete,
      next: complete ? null : {'n': from + 2},
    );
  }
}

Future<void> _settle() => Future<void>.delayed(Duration.zero);

void main() {
  late _Pages pages;
  late ProviderContainer container;
  late NotifierProvider<StockWalk<int>, StockWalkState<int>> walk;

  setUp(() {
    pages = _Pages();
    walk = NotifierProvider<StockWalk<int>, StockWalkState<int>>(
      () => StockWalk<int>((ref) => pages.read),
    );
    container = ProviderContainer();
    addTearDown(container.dispose);
  });

  test('the first page, then each page from the cursor the last one gave, to the end', () async {
    container.listen(walk, (_, _) {});
    expect(container.read(walk).isFirstLoad, isTrue);
    await _settle();
    expect(container.read(walk).rows, [0, 1]);
    await container.read(walk.notifier).loadMore();
    await container.read(walk.notifier).loadMore();
    final state = container.read(walk);
    expect(state.rows, [0, 1, 2, 3, 4, 5]);
    expect(state.complete, isTrue);
    expect(state.canLoadMore, isFalse);
    expect(pages.asked, [
      null,
      {'n': 2},
      {'n': 4},
    ]);
    expect(state.first?.rows, [0, 1], reason: 'the first page stays readable');
  });

  test(
    'a failed page keeps the rows shown and the same cursor is asked again',
    () async {
      container.listen(walk, (_, _) {});
      await _settle();
      pages.failAt = 2;
      await container.read(walk.notifier).loadMore();
      var state = container.read(walk);
      expect(state.error, isA<StateError>());
      expect(state.rows, [
        0,
        1,
      ], reason: 'a failure is never shown as an empty list');
      expect(state.failedFirst, isFalse);
      await container.read(walk.notifier).loadMore();
      state = container.read(walk);
      expect(state.error, isNull);
      expect(state.rows, [0, 1, 2, 3]);
      expect(pages.asked, [
        null,
        {'n': 2},
        {'n': 2},
      ]);
    },
  );

  test('a reload starts again from the first page', () async {
    container.listen(walk, (_, _) {});
    await _settle();
    await container.read(walk.notifier).loadMore();
    await container.read(walk.notifier).reload();
    expect(container.read(walk).rows, [0, 1]);
    expect(pages.asked.last, isNull);
  });

  test('read again from outside, the rows stay until the new ones are there, as far as the person had read (#5851)', () async {
    final shown = <List<int>>[];
    container.listen(walk, (_, next) => shown.add(next.rows));
    await _settle();
    await container.read(walk.notifier).loadMore();
    shown.clear();
    pages
      ..asked.clear()
      ..added = 10;

    container.invalidate(walk);
    await _settle();
    expect(shown.first, [0, 1, 2, 3], reason: 'never blank while the server answers');
    expect(container.read(walk).rows, [10, 11, 12, 13]);
    expect(container.read(walk).loading, isFalse);
    expect(pages.asked, [null, {'n': 2}], reason: 'the two pages that were open, no more');
    expect(shown, everyElement(hasLength(4)));
  });

  test('when the rows cannot be read again they stay, and asking once more reads them, not the page after them (#5851)', () async {
    container.listen(walk, (_, _) {});
    await _settle();
    pages
      ..added = 10
      ..failAt = 0;
    container.invalidate(walk);
    await _settle();
    expect(container.read(walk).error, isA<StateError>());
    expect(container.read(walk).rows, [0, 1]);

    await container.read(walk.notifier).loadMore();
    expect(container.read(walk).error, isNull);
    expect(container.read(walk).rows, [10, 11]);
  });

  test('the page of a reading that was started again is dropped when it answers late (#5851)', () async {
    container.listen(walk, (_, _) {});
    await _settle();
    final late = pages.hold = Completer<void>();
    unawaited(container.read(walk.notifier).loadMore());
    await _settle();
    pages
      ..hold = null
      ..added = 10;
    container.invalidate(walk);
    await _settle();
    late.complete();
    await _settle();
    expect(container.read(walk).rows, [10, 11]);
  });
}
