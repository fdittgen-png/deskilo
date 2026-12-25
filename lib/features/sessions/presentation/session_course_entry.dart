// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A course a person is in, as one entry: its title, the next date, how many are to come, what is open, and "Cancel the
// course", which asks first and says what happens to the amount. What it ended with is the server's answer. A course given
// up but still owed stays an entry until it is settled. In the person's own list, which holds several businesses, it is an
// entry of Me in the colour of its business.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/time/clock.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/me_kit/me_entry.dart';
import '../../../core/ui/me_kit/me_face.dart';
import '../../../core/ui/open_modal.dart';
import '../application/session_course_commands.dart';
import '../domain/course_places.dart';
import '../domain/session_courses.dart';
import 'session_course_refusal_words.dart';
import 'session_course_words.dart';

/// The entry of [place].
class SessionCourseEntry extends ConsumerStatefulWidget {
  const SessionCourseEntry({
    super.key,
    required this.place,
    required this.clock,
    required this.cancel,
    required this.onCancelled,
    required this.dates,
    this.business,
    this.hue,
  });

  final CoursePlace place;
  final CourseClock clock;

  /// Gives the course up; sent again after a lost answer it asks for the first one.
  final Future<CourseOutcome<CourseCancelled>> Function() cancel;

  /// Called once the course was given up, so that what it changed is read again.
  final VoidCallback onCancelled;

  /// The dates to come, shown when the entry is opened.
  final List<Widget> dates;

  /// The name of the business, where the list holds several.
  final String? business;

  /// The colour of the business in Me, where the entry is one of the person's own list.
  final Color? hue;

  @override
  ConsumerState<SessionCourseEntry> createState() => _SessionCourseEntryState();
}

class _SessionCourseEntryState extends ConsumerState<SessionCourseEntry> {
  bool _busy = false;

  CoursePlace get _place => widget.place;

  /// What giving the course up means for its amount, as far as the app knows it: the answer has the last word.
  String _question() {
    final l10n = context.l10n;
    final enrolment = _place.enrolment;
    final price = enrolment.priceMinor ?? 0;
    final deadline = enrolment.cancelDeadline;
    final late = enrolment.lateAt(ref.read(clockProvider).now());
    final amount = widget.clock.format.money(
      price,
      currency: enrolment.currency ?? _place.course.currency,
    );
    return [
      l10n.courseCancelBody(_place.course.title),
      if (price > 0) ...[
        if (deadline != null && late) ...[
          l10n.courseCancelPassed(widget.clock.when(deadline)),
          if (_place.paid)
            l10n.courseCancelLatePaid(amount)
          else
            l10n.courseCancelLate(amount),
        ] else if (deadline != null) ...[
          l10n.courseCancelUntil(widget.clock.when(deadline)),
          l10n.courseCancelInTime,
        ],
      ],
    ].join('\n\n');
  }

  /// Asks, then gives the course up.
  Future<void> _ask() async {
    final l10n = context.l10n;
    final go = await showAppDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        scrollable: true,
        title: Text(l10n.courseCancel),
        content: Text(
          _question(),
          key: const ValueKey('course-cancel-question'),
        ),
        actions: [
          TextButton(
            key: const ValueKey('course-cancel-keep'),
            onPressed: () => Navigator.of(dialog).pop(false),
            child: Text(l10n.courseKeep),
          ),
          FilledButton(
            key: const ValueKey('course-cancel-confirm'),
            onPressed: () => Navigator.of(dialog).pop(true),
            child: Text(l10n.courseCancel),
          ),
        ],
      ),
    );
    if (go == true && mounted) await _send();
  }

  /// Sends the cancellation and says how it ended; a lost answer offers to send it again.
  Future<void> _send() async {
    if (_busy || !mounted) return;
    setState(() => _busy = true);
    final outcome = await widget.cancel();
    if (!mounted) return;
    setState(() => _busy = false);
    final l10n = context.l10n;
    switch (outcome) {
      case CourseDone(:final answer):
        AppSnack.success(
          context,
          courseCancelledText(l10n, widget.clock.format, _place, answer),
        );
        widget.onCancelled();
      case CourseRefused(:final error):
        AppSnack.error(context, courseRefusedText(context, error));
      case CourseLost():
        AppSnack.error(
          context,
          l10n.sessionBookingLost,
          action: SnackBarAction(
            key: const ValueKey('course-cancel-again'),
            label: l10n.sessionBookingSendAgain,
            onPressed: _send,
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final id = _place.course.id;
    final money = courseMoneyText(l10n, widget.clock.format, _place);
    final deadline = _place.enrolment.cancelDeadline;
    final now = ref.watch(clockProvider).now();
    final count = l10n.courseDatesToCome(_place.dates.length);
    final hue = widget.hue;
    final quiet = hue == null ? theme.textTheme.bodySmall : null;
    final said = [
      if (widget.business case final name?) Text(name, style: quiet),
      if (!_place.enrolment.active)
        Text(l10n.courseGivenUp, key: ValueKey('course-given-up-$id')),
      if (_place.dates.firstOrNull case final next?)
        Text(
          l10n.courseNext(widget.clock.when(next.startsAt)),
          key: ValueKey('course-next-$id'),
        ),
      if (money != null)
        Text(
          money,
          key: ValueKey('course-money-$id'),
          style: hue == null ? theme.textTheme.labelLarge : null,
        ),
      if (_place.cancellable &&
          (_place.enrolment.priceMinor ?? 0) > 0 &&
          deadline != null &&
          deadline.isAfter(now))
        Text(
          l10n.courseCancelUntil(widget.clock.when(deadline)),
          key: ValueKey('course-deadline-$id'),
          style: quiet,
        ),
    ];
    final cancel = _place.cancellable
        ? TextButton(
            key: ValueKey('course-cancel-$id'),
            onPressed: _busy ? null : _ask,
            child: Text(
              l10n.courseCancel,
              semanticsLabel: l10n.sessionActOn(
                l10n.courseCancel,
                _place.course.title,
              ),
            ),
          )
        : null;
    final dates = _place.dates.isEmpty
        ? null
        : ExpansionTile(
            key: ValueKey('course-dates-$id'),
            tilePadding: hue == null ? EdgeInsets.zero : null,
            title: Text(count),
            children: widget.dates,
          );
    if (hue != null) {
      final next = _place.dates.firstOrNull;
      final day = next == null ? null : meDayColumn(widget.clock.format, widget.clock.wall(next.startsAt));
      return Column(
        key: ValueKey('course-entry-$id'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MeEntry(
            title: _place.course.title,
            hue: hue,
            standing: _place.enrolment.active ? MeStanding.settled : MeStanding.over,
            from: day?.from,
            to: day?.to,
            face: day == null ? MeFace.sign(Icons.event_repeat_outlined, hue: hue) : null,
            lines: said,
            button: cancel,
          ),
          ?dates,
        ],
      );
    }
    return Card(
      key: ValueKey('course-entry-$id'),
      elevation: 0,
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Padding(
        padding: AppSpacing.smAll,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(_place.course.title, style: theme.textTheme.titleMedium),
            ...said,
            ?dates,
            if (cancel != null)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: cancel,
              ),
          ],
        ),
      ),
    );
  }
}
