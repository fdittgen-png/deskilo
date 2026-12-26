// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the page of a file says about where the file stands, and the one thing to do next.
import '../../../l10n/app_localizations.dart';
import '../application/take_on_run.dart';
import '../domain/take_on_batch.dart';
import '../domain/take_on_failure.dart';
import 'take_on_problem_text.dart';

/// The one thing to do next with a file.
enum TakeOnNext {
  /// Go on checking, adding or taking back where it stopped.
  goOn,

  /// Add the accepted lines.
  add,

  /// Choose the file once more.
  chooseAgain,

  /// Look at the records it made.
  show,
}

/// Where a file stands, in words: the [headline], a [note] below it, how far the running step is, and what is [next].
class TakeOnFileStanding {
  /// The words of one state.
  const TakeOnFileStanding(this.headline, {this.note, this.unpriced, this.part, this.next});

  /// Where it stands.
  final String headline;

  /// What else a person should know, or null.
  final String? note;

  /// How many lines have no price, before they are added; null when all have one.
  final String? unpriced;

  /// How much of the running step is done, from 0 to 1, or null when none runs.
  final double? part;

  /// What the person can do, or null when there is nothing.
  final TakeOnNext? next;

  /// The words for [batch] at [progress]; [number] writes a count in the person's own format. [backOn] is the day the
  /// file was taken back, or null when this page did not see it: the list of files does not keep it.
  factory TakeOnFileStanding.of(
    AppLocalizations l10n,
    TakeOnBatch batch,
    TakeOnProgress progress,
    String Function(int count) number, {
    String? backOn,
  }) {
    final now = progress.standing ?? TakeOnStanding.ofBatch(batch);
    if (now.state == TakeOnState.unknown) return TakeOnFileStanding(l10n.takeOnResultUnknown);
    final words = _Words(l10n, progress, now, number);
    // taking back needs no values: a file whose values are emptied goes back as every other one
    final back = progress.step == TakeOnStep.takingBack || progress.step == TakeOnStep.takenBack;
    if (!back && words.gone(batch)) return words.chooseAgain();
    return switch (progress.step) {
      TakeOnStep.staged || TakeOnStep.checking => words.checking(),
      TakeOnStep.checked => words.checked(),
      TakeOnStep.adding => words.adding(),
      TakeOnStep.added => words.added(),
      TakeOnStep.takingBack => words.takingBack(),
      TakeOnStep.takenBack => words.takenBack(backOn),
    };
  }
}

/// The words of every step of one file.
class _Words {
  _Words(this.l10n, this.progress, this.now, this.number);

  final AppLocalizations l10n;
  final TakeOnProgress progress;
  final TakeOnStanding now;
  final String Function(int count) number;

  /// What the file brings, for the texts that change with it.
  String get kind => now.kind?.wire ?? 'other';

  int get _all => progress.all;
  String get _done => number(progress.done);
  double get _part => _all == 0 ? 0 : progress.done / _all;

  /// Whether the file can only go on when it is chosen once more: its values are emptied while lines are open, or it was
  /// taken back meanwhile.
  bool gone(TakeOnBatch batch) => switch (progress.failure) {
    TakeOnRefused(why: TakeOnRefusal.batchValuesGone || TakeOnRefusal.batchUndone) => true,
    _ => batch.emptiedAt != null && (now.left > 0 || now.toWrite > 0),
  };

  /// Why it goes on only with the file, below how far the adding came.
  TakeOnFileStanding chooseAgain() {
    final failure = progress.failure;
    // without a refusal it was the list that said that the values are gone
    final why = failure is TakeOnRefused ? takeOnFailureText(l10n, failure, number) : l10n.takeOnFileValuesGone;
    return progress.step == TakeOnStep.adding
        ? TakeOnFileStanding(_addingStopped(), note: why, next: TakeOnNext.chooseAgain)
        : TakeOnFileStanding(why, next: TakeOnNext.chooseAgain);
  }

  /// The lines are being checked, or that stopped.
  TakeOnFileStanding checking() => progress.working
      ? TakeOnFileStanding(l10n.takeOnCheckingLines(_all, _done, number(_all)), part: _part)
      : _stopped(l10n.takeOnCheckingStopped(_all, _done, number(_all)));

  /// The lines without a price, which come in as not for sale, with the names the server gave.
  String? _unpriced() {
    final (:count, :names) = now.notForSale;
    if (count == 0 || names.isEmpty) return null;
    final said = [...names, if (count > names.length) '…'].reduce(l10n.commaPair);
    return l10n.takeOnNotForSale(count, number(count), said);
  }

  /// Every line has its verdict and nothing is written.
  TakeOnFileStanding checked() {
    final headline = now.toWrite == 0
        ? l10n.takeOnCanAddNone
        : l10n.takeOnCanAdd(kind, now.toWrite, number(now.toWrite));
    if (progress.failure != null) return _stopped(headline);
    final rest = [
      if (now.counts.refused case final n when n > 0) l10n.takeOnRefusedLines(n, number(n)),
      if (now.counts.known case final n when n > 0) l10n.takeOnAlreadyThere(kind, n, number(n)),
    ];
    return TakeOnFileStanding(
      headline,
      note: rest.isEmpty ? l10n.takeOnNotYet : l10n.takeOnNotYetAfter(rest.reduce(l10n.commaPair)),
      unpriced: now.toWrite > 0 ? _unpriced() : null,
      next: now.toWrite > 0 ? TakeOnNext.add : null,
    );
  }

  /// The records are being added, or that stopped. A file whose adding stopped earlier only says how many lines wait
  /// until the server has told how many are written.
  TakeOnFileStanding adding() => progress.working && now.written != null
      ? TakeOnFileStanding(l10n.takeOnAddingOf(kind, _all, _done, number(_all)), part: _part)
      : _stopped(_addingStopped());

  /// Every accepted line is added.
  TakeOnFileStanding added() {
    final written = now.written ?? now.counts.accepted;
    final rest = [
      if (now.counts.refused case final n when n > 0) l10n.takeOnResultRefused(n, number(n)),
      if (now.counts.known case final n when n > 0) l10n.takeOnResultKnown(n, number(n)),
    ];
    return TakeOnFileStanding(
      written == 0 ? l10n.takeOnResultNothing : l10n.takeOnAdded(kind, written, number(written)),
      note: rest.isEmpty ? null : rest.reduce(l10n.commaPair),
      next: written > 0 && now.kind != null ? TakeOnNext.show : null,
    );
  }

  /// What it wrote is being taken back, or that stopped. What is in the way is listed below the card.
  TakeOnFileStanding takingBack() => progress.working
      ? TakeOnFileStanding(l10n.takeOnTakingBack(kind, _all, _done, number(_all)), part: _part)
      : _stopped(
          l10n.takeOnTakingBackStopped(kind, _all, _done, number(_all)),
          nothingLost: l10n.takeOnTakingBackNothingLost,
        );

  /// It was taken back, on the day [on] when this page saw it. How many records that were is only known then: later the
  /// list of files counts the lines that were never added with them.
  TakeOnFileStanding takenBack(String? on) => on == null
      ? TakeOnFileStanding(l10n.takeOnResultUndone, note: l10n.takeOnTakenBackAgain, next: TakeOnNext.chooseAgain)
      : TakeOnFileStanding(
          l10n.takeOnTakenBackOn(on),
          note: _all == 0
              ? l10n.takeOnTakenBackAgain
              : l10n.takeOnTakenBackAfter(l10n.takeOnTakenBackDone(kind, _all, number(_all))),
          next: TakeOnNext.chooseAgain,
        );

  String _addingStopped() => switch (now) {
    TakeOnStanding(written: _?) => l10n.takeOnAddingStopped(kind, _all, _done, number(_all)),
    TakeOnStanding(toWrite: 0) => l10n.takeOnResultWaitingSome,
    _ => l10n.takeOnResultWaiting(now.toWrite, number(now.toWrite)),
  };

  /// A step that stopped at [headline]: why, and going on where that can help. [nothingLost] is what a lost connection
  /// means for the step when it is not checking or adding.
  TakeOnFileStanding _stopped(String headline, {String? nothingLost}) {
    final failure = progress.failure;
    return TakeOnFileStanding(
      headline,
      note: switch (failure) {
        null => null,
        TakeOnNotReached() => nothingLost ?? l10n.takeOnNothingLost,
        _ => takeOnFailureText(l10n, failure, number),
      },
      next: switch (failure) {
        TakeOnNotAllowed() => null,
        TakeOnRefused(:final why) when why != TakeOnRefusal.batchUnchecked => null,
        _ => TakeOnNext.goOn,
      },
    );
  }
}
