// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4414 -- a stock read that failed is shown by the shared read-failure view
// (lib/core/ui/async_read_body.dart): whether the connection, the access or
// the read failed, and Try again. The keys stay each section's own
// (`<name>-failed`, `<name>-retry`, `<name>-empty`), as the screens and their
// tests name them.
//
// #4795 slice 4 -- the stock pages are drawn with the kit (`MasterListPage`, `pageBar`, `RecordsTable`); what is
// left here is the stock's keys on the kit's read answer (`AsyncReadBody`) and the reload of a page's reads.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderOrFamily;

import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/empty_state.dart';

/// The failed read of [error] in the section [keyName], with [onRetry].
class StockReadFailed extends StatelessWidget {
  const StockReadFailed({
    super.key,
    required this.keyName,
    required this.error,
    required this.onRetry,
  });

  final String keyName;
  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => KeyedSubtree(
    key: ValueKey('$keyName-failed'),
    child: ReadFailureBanner(
      error: error,
      onRetry: onRetry,
      retryKey: ValueKey('$keyName-retry'),
    ),
  );
}

/// The answer of one stock read on the kit's [AsyncReadBody]: the progress while there is no answer; the failure
/// with Try again, never drawn as an empty list; the [empty] sentence under [emptyIcon] when [isEmpty]; and [data]
/// otherwise. [fills] takes the room it is given (a page's table), else the height of what it shows (a section).
/// The keys are the section's own: `<keyName>-failed`, `<keyName>-retry`, `<keyName>-empty`.
class StockRead<T> extends StatelessWidget {
  const StockRead({
    super.key,
    required this.keyName,
    required this.value,
    required this.onRetry,
    required this.data,
    this.isEmpty,
    this.empty,
    this.emptyIcon = Icons.inventory_2_outlined,
    this.fills = false,
  });

  final String keyName;
  final AsyncValue<T> value;
  final VoidCallback onRetry;
  final Widget Function(T value) data;

  /// Whether a value is the empty answer; with [empty], the sentence shown instead of [data].
  final bool Function(T value)? isEmpty;
  final String? empty;
  final IconData emptyIcon;
  final bool fills;

  Widget _data(T v) {
    final words = empty;
    if (words != null && (isEmpty?.call(v) ?? false)) {
      return EmptyState(key: ValueKey('$keyName-empty'), icon: emptyIcon, title: words);
    }
    return data(v);
  }

  @override
  Widget build(BuildContext context) {
    final failed = value.hasError && !value.isLoading ? ValueKey('$keyName-failed') : null;
    final retry = ValueKey('$keyName-retry');
    return fills
        ? AsyncReadBody<T>(
            value: value,
            onRetry: onRetry,
            retryKey: retry,
            failureKey: failed,
            isEmpty: isEmpty,
            data: _data,
          )
        : AsyncReadBody<T>.part(
            value: value,
            onRetry: onRetry,
            retryKey: retry,
            failureKey: failed,
            isEmpty: isEmpty,
            data: _data,
          );
  }
}

/// The reload of a stock page's bar: reads [reads] again.
class StockReload extends ConsumerWidget {
  const StockReload({required Key super.key, required this.reads});

  final List<ProviderOrFamily> reads;

  @override
  Widget build(BuildContext context, WidgetRef ref) => IconButton(
    key: const ValueKey('stock-reload-button'),
    icon: const Icon(Icons.refresh),
    tooltip: context.l10n.overviewLayoutReload,
    onPressed: () {
      for (final p in reads) {
        ref.invalidate(p);
      }
    },
  );
}
