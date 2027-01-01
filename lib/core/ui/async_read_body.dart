// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3061 — the one answer to "what does a list show while its read is in
// flight, failed or refused": the content when there is any, a quiet
// progress line while it is refreshed, and a failure that says what kind it
// is and offers the same read again. A failure is never drawn as an empty
// list.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderBase;

import '../cache/read_failure.dart';
import '../l10n/context_l10n.dart';
import '../state/kept_unless_refused.dart';
import '../theme/app_spacing.dart';
import 'inline_banner.dart';
import 'loading_view.dart';
import 'read_failure_words.dart';

/// The failed read of [error], in words a person can act on: no connection,
/// too long, no access, or a plain failure ([readFailureWords]); with "Try again" repeating the same read.
/// Announced once when it appears (a live region), never the list around it.
class ReadFailureBanner extends StatelessWidget {
  const ReadFailureBanner({
    super.key,
    required this.error,
    required this.onRetry,
    this.retryKey = const ValueKey('inline-banner-action'),
    this.refusal,
  });

  final Object error;
  final VoidCallback onRetry;

  /// #4414 — a typed refusal's own words (a quote this person may not see,
  /// a feature switched off): said instead of the classified ones, with the
  /// same Try again. Null words the failure by its kind.
  final String? refusal;

  /// The Try again button's key, for a screen that names its own retry.
  final Key retryKey;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final (:icon, :text) = switch (refusal) {
      final words? => (icon: Icons.lock_outline, text: words),
      null => readFailureWords(l10n, error),
    };
    return Semantics(
      liveRegion: true,
      child: InlineBanner(
        key: const ValueKey('read-failure'),
        icon: icon,
        text: text,
        // A denial does not get better by asking again, but the person may
        // have just been given the access: the way forward stays.
        actionLabel: l10n.commonRetry,
        onAction: onRetry,
        actionKey: retryKey,
      ),
    );
  }
}

/// Loading, content, refresh and failure of one [AsyncValue].
///
/// - no value yet and no error: [LoadingView] (distinct from empty);
/// - a value: [data], with a thin progress line while it is refreshed and a
///   [ReadFailureBanner] above it when the refresh failed (the old content
///   stays);
/// - a refresh the server refused, because this person may not read it (any
///   more): the failure alone, until the server gives an answer again;
/// - an error with nothing to show ([isEmpty] counts an empty answer of
///   before as nothing): [ReadFailureBanner] alone, replaced by
///   [LoadingView] while Try again is in flight.
///
/// [AsyncReadBody.new] fills the room it is given (a page's body);
/// [AsyncReadBody.part] is one part of a page that scrolls and takes only
/// the height of what it shows.
class AsyncReadBody<T> extends StatelessWidget {
  const AsyncReadBody({
    super.key,
    required this.value,
    required this.onRetry,
    required this.data,
    this.refusal,
    this.retryKey,
    this.failureKey,
    this.isEmpty,
  }) : _fills = true;

  /// The same answer for a read that is one part of a scrolling page: no
  /// height of its own, [data] under the progress line and the failure.
  const AsyncReadBody.part({
    super.key,
    required this.value,
    required this.onRetry,
    required this.data,
    this.refusal,
    this.retryKey,
    this.failureKey,
    this.isEmpty,
  }) : _fills = false;

  final AsyncValue<T> value;

  /// Repeats the same read (invalidates the provider behind [value]).
  final VoidCallback onRetry;

  final Widget Function(T value) data;

  /// A typed refusal's own words for the error of the read, or null for a
  /// failure worded by its kind ([ReadFailureBanner.refusal]).
  final String? Function(Object error)? refusal;

  /// The Try again button's key, for a page that names its own retry.
  final Key? retryKey;

  /// The key of the failure, for a page that names it. The page's own content keeps its place in the tree beside it, with
  /// everything typed into it.
  final Key? failureKey;

  /// Whether an answer says "nothing there". When given, a refresh that
  /// failed over such an answer shows the failure alone: "nothing yet" is
  /// not repeated under a read that failed.
  final bool Function(T value)? isEmpty;

  final bool _fills;

  Widget _failure() {
    final error = value.error!;
    final words = refusal?.call(error);
    final banner = switch (retryKey) {
      final key? => ReadFailureBanner(
        error: error,
        onRetry: onRetry,
        refusal: words,
        retryKey: key,
      ),
      null => ReadFailureBanner(error: error, onRetry: onRetry, refusal: words),
    };
    return failureKey == null ? banner : KeyedSubtree(key: failureKey, child: banner);
  }

  @override
  Widget build(BuildContext context) {
    // what the server says this person may not read is not shown from before either
    final value = keptUnlessRefused(this.value, refuses: refusesTheReader);
    final staleEmpty =
        value.hasValue &&
        value.hasError &&
        (isEmpty?.call(value.requireValue) ?? false);
    if (value.hasValue && !staleEmpty) {
      final content = data(value.requireValue);
      return Column(
        mainAxisSize: _fills ? MainAxisSize.max : MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (value.isLoading)
            const LinearProgressIndicator(key: ValueKey('read-refreshing')),
          if (value.hasError) _failure(),
          if (_fills) Expanded(child: content) else content,
        ],
      );
    }
    // Try again in flight: the failure gives way to the progress, not the
    // other way round, so the person sees the request was taken.
    if (value.hasError && !value.isLoading) {
      return _fills
          ? ListView(padding: AppSpacing.mdAll, children: [_failure()])
          : _failure();
    }
    return const LoadingView();
  }
}

/// #3680 — what several reads a figure is built from have answered: all of
/// them (each holds a value; a refresh keeps the one it had), or not yet, or
/// one failed. Zero is only ever a successful answer: a screen shows its
/// figure only when [answered], and [standIn] otherwise — the progress, or
/// the failure with Try again — never the figure of an empty list.
class ReadsAnswer {
  const ReadsAnswer._({required this.waiting, this.failure});

  /// Nothing to wait for: a view that reads nothing more.
  const ReadsAnswer.answered() : waiting = false, failure = null;

  /// The answer of [reads].
  factory ReadsAnswer.of(Iterable<AsyncValue<Object?>> reads) {
    Object? failure;
    var waiting = false;
    for (final r in reads) {
      if (r.hasValue) continue;
      if (r.hasError && !r.isLoading) {
        failure ??= r.error;
      } else {
        waiting = true;
      }
    }
    return ReadsAnswer._(waiting: waiting, failure: failure);
  }

  /// The answer of [reads] for a form or a picker that offers a list of the
  /// open business: a value kept from another input, or beside a failure, does
  /// not count, so the list of the business before is waited out and a read
  /// that failed says so (`settled` in core/state/settled_value.dart).
  factory ReadsAnswer.settled(Iterable<AsyncValue<Object?>> reads) =>
      ReadsAnswer.of([
        for (final r in reads)
          if (r.isReloading || r.hasError) r.unwrapPrevious() else r,
      ]);

  /// A read is still running (and none has failed).
  final bool waiting;

  /// The first read that failed with nothing to show, or null.
  final Object? failure;

  /// Every read holds a value.
  bool get answered => failure == null && !waiting;

  /// What stands in for the figure while it cannot be shown; null when
  /// [answered]. [onRetry] repeats the reads (invalidates their providers).
  Widget? standIn({required VoidCallback onRetry}) => answered
      ? null
      : failure != null
      ? ReadFailureBanner(error: failure!, onRetry: onRetry)
      : const LoadingView();
}

/// #3680 — the stand-in for [providers] while they did not all answer (the
/// progress, or the failure with Try again repeating every one of them);
/// null once they did. One line at a screen that reads a list:
///
///     final standIn = readsStandIn(ref, [suppliersProvider(id)]);
///     if (standIn != null) return standIn;
///
/// [settled] asks as [ReadsAnswer.settled]: for what offers the list to choose
/// from, where an item of the business before could be taken and saved.
Widget? readsStandIn(
  WidgetRef ref,
  List<ProviderBase<AsyncValue<Object?>>> providers, {
  bool settled = false,
}) {
  final reads = [for (final p in providers) ref.watch(p)];
  return (settled ? ReadsAnswer.settled(reads) : ReadsAnswer.of(reads)).standIn(
    onRetry: () {
      for (final p in providers) {
        ref.invalidate(p);
      }
    },
  );
}
