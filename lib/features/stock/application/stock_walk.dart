// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4161 (B) -- a walk over the pages of one stock read: the first page, then
// each page from the cursor the last one gave. A failed page keeps the rows
// already shown and the cursor, so the same page can be asked again; a
// refusal or a failure is never shown as an empty list. #4401: the one walk
// of stock -- on hand, the movements, the registry of items and the goods of
// a document each give it their page function.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/trace/trace_logger.dart';
import '../domain/stock_page.dart';

/// What one walk reads: a business, and the filters the person chose.
typedef StockFilters = ({
  String workspaceId,
  String? itemId,
  String? locationId,
});

/// The rows read so far, and where the walk stands.
class StockWalkState<T> {
  const StockWalkState({
    this.rows = const [],
    this.next,
    this.complete = false,
    this.loading = true,
    this.error,
    this.first,
  });

  final List<T> rows;

  /// The first page as read: what the read says as a whole beside its rows (the goods of a document say whether a
  /// recorded link reaches them).
  final StockPage<T>? first;

  /// The cursor of the last page, when more follows.
  final StockCursor? next;

  /// Nothing follows the rows shown.
  final bool complete;

  /// A page is being read.
  final bool loading;

  /// Why the last page could not be read: the rows above stay, and the same
  /// page can be asked again.
  final Object? error;

  bool get isFirstLoad => loading && rows.isEmpty && error == null;
  bool get failedFirst => error != null && rows.isEmpty;
  bool get canLoadMore => !complete && !loading && next != null;
}

/// The walk of one read.
class StockWalk<T> extends Notifier<StockWalkState<T>> {
  StockWalk(this._read);

  /// The page function: given the walk's [Ref], reads the page after a cursor (the first when null).
  final Future<StockPage<T>> Function(StockCursor? after) Function(Ref ref)
  _read;

  /// Which reading of the walk a page belongs to: the page of an earlier one is dropped when it answers.
  int _reading = 0;

  /// The rows shown could not be read again: asking once more reads them again, not the page after them.
  bool _outdated = false;

  /// Read again (after a save, after a break, when the page opens on old rows), the rows stay until the new ones are there.
  @override
  StockWalkState<T> build() {
    final shown = stateOrNull ?? const StockWalkState();
    unawaited(Future.microtask(() => _fromTheStart(rows: shown.rows.length)));
    return StockWalkState(rows: shown.rows, next: shown.next, first: shown.first);
  }

  /// Reads the next page, or the first. Asking again after a failure asks
  /// the same page.
  Future<void> loadMore({bool first = false}) async {
    final current = state;
    if (!first && (current.loading || current.complete)) return;
    if (first || _outdated) return _fromTheStart(rows: current.rows.length);
    await _pages(current, (read) async {
      final page = await read(current.next);
      return StockWalkState(
        rows: [...current.rows, ...page.rows],
        next: page.next,
        complete: page.complete,
        loading: false,
        first: current.first,
      );
    });
  }

  /// Starts again from the first page.
  Future<void> reload() async {
    state = const StockWalkState();
    await loadMore(first: true);
  }

  /// Reads from the first page on, as many pages as the [rows] shown took, so that a reader keeps their place.
  Future<void> _fromTheStart({required int rows}) async {
    if (!ref.mounted) return;
    _outdated = true;
    await _pages(state, (read) async {
      final head = await read(null);
      var page = head;
      final all = [...head.rows];
      while (all.length < rows && !page.complete && page.next != null) {
        page = await read(page.next);
        all.addAll(page.rows);
      }
      return StockWalkState(rows: all, next: page.next, complete: page.complete, loading: false, first: head);
    });
  }

  /// Shows [current] as loading, then what [reading] read; a failure keeps the rows and the cursor of [current].
  Future<void> _pages(
    StockWalkState<T> current,
    Future<StockWalkState<T>> Function(Future<StockPage<T>> Function(StockCursor? after) read) reading,
  ) async {
    final mine = ++_reading;
    state = StockWalkState(rows: current.rows, next: current.next, first: current.first);
    StockWalkState<T> read;
    try {
      read = await reading(_read(ref));
    } on Object catch (error, stack) {
      TraceLogger.instance.warn('stock', 'a stock page could not be read', error: error, stackTrace: stack);
      if (!ref.mounted || mine != _reading) return;
      state = StockWalkState(
        rows: current.rows,
        next: current.next,
        loading: false,
        error: error,
        first: current.first,
      );
      return;
    }
    if (!ref.mounted || mine != _reading) return;
    _outdated = false;
    state = read;
  }
}
