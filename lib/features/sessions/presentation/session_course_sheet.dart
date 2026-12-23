// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A course is booked, or asked for, as one thing: its price, what single dates paid before take off it, until when it can be
// given up, every date still to come, and one button that stays in view. The same sheet books it for a client. The price
// sent is the one shown: when it has changed the refusal says so, the course is read again and the person presses again.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/time/clock.dart';
import '../../../core/trace/refusal_text.dart';
import '../../../core/ui/adaptive/task_surface.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/inline_banner.dart';
import '../application/session_course_commands.dart';
import '../application/session_join_request_commands.dart';
import '../domain/session_join_requests.dart';
import '../providers/session_course_providers.dart';
import '../providers/session_join_request_providers.dart';
import 'session_course_refusal_words.dart';
import 'session_course_words.dart';

/// The key the message field and its problem share.
const _messageField = 'courseRequestMessage';

/// Opens the course [courseSeriesId] for [memberId], [client] their name when they are not the reader; true once it was
/// booked or asked for.
Future<bool> showCourseSheet(
  BuildContext context, {
  required String workspaceId,
  required String courseSeriesId,
  required String memberId,
  String? client,
}) async =>
    await showTask<bool>(
      context,
      size: TaskSize.standard,
      builder: (_) => _CourseSheet(
        workspaceId: workspaceId,
        courseSeriesId: courseSeriesId,
        memberId: memberId,
        client: client,
      ),
    ) ??
    false;

/// The sheet of one course for one person.
class _CourseSheet extends ConsumerStatefulWidget {
  const _CourseSheet({
    required this.workspaceId,
    required this.courseSeriesId,
    required this.memberId,
    this.client,
  });

  final String workspaceId;
  final String courseSeriesId;
  final String memberId;
  final String? client;

  @override
  ConsumerState<_CourseSheet> createState() => _CourseSheetState();
}

class _CourseSheetState extends ConsumerState<_CourseSheet> {
  final _message = TextEditingController();

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  /// Whether [course] is asked for: whoever books for a client books it, the server allows them to.
  bool _asks(SessionCourse course) =>
      course.join == SessionJoinMode.request && widget.client == null;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final provider = sessionCoursesProvider((
      workspaceId: widget.workspaceId,
      memberId: widget.memberId,
    ));
    final read = ref.watch(provider);
    final courses = read.settled;
    final course = courses
        ?.where((c) => c.id == widget.courseSeriesId)
        .firstOrNull;
    final asks = course != null && _asks(course);
    final max = ref
        .watch(sessionJoinSettingsProvider(widget.workspaceId))
        .messageMax;
    // #4414 kept: the button does not wait for a read that failed; the banner in the sheet says so and offers it again
    final waits = !read.hasError && read.isLoading;
    return AppFormSheet(
      title: course?.title ?? l10n.courseBook,
      submitKey: const ValueKey('course-submit'),
      submitWaits: waits,
      // still read: the button stands and waits
      submitLabel: course == null
          ? (waits ? l10n.courseBook : null)
          : _button(course),
      validate: () => asks && joinTextTooLong(_message.text, max)
          ? {_messageField: l10n.refusalSessionRequestMessageLong(max)}
          : const {},
      onSubmit: () => switch (course) {
        final it? => asks ? _ask(it, max) : _book(it),
        null => Future.value(l10n.sessionBookingFailed),
      },
      builder: (context, refresh) => _content(read, course, max),
    );
  }

  /// What the sheet shows of [read]: who it is for, then [course] as it stands; [max] is how long a message may be.
  List<Widget> _content(
    AsyncValue<List<SessionCourse>> read,
    SessionCourse? course,
    int max,
  ) {
    final l10n = context.l10n;
    final asks = course != null && _asks(course);
    return [
      if (widget.client case final name?)
        Text(l10n.courseForClient(name), key: const ValueKey('course-for')),
      if (read.hasError)
        ReadFailureBanner(
          error: read.error!,
          onRetry: () => ref.invalidate(sessionCoursesProvider),
        )
      else if (course != null) ...[
        ..._lines(course, asks),
        if (asks && course.bookable && max > 0) ..._messageLines(max),
        if (course.dates.isNotEmpty) ..._dateLines(course),
      ] else if (read.hasValue)
        Text(l10n.courseNoneToCome, key: const ValueKey('course-none')),
    ];
  }

  /// The button of [course], with what is then owed; null where it can be neither booked nor asked for.
  String? _button(SessionCourse course) {
    final l10n = context.l10n;
    if (!course.bookable) return null;
    if (_asks(course)) return l10n.courseAsk;
    return course.owedMinor > 0
        ? l10n.courseBookFor(
            CourseClock.of(context).amount(course.owedMinor, course.currency),
          )
        : l10n.courseBook;
  }

  /// The message a request may carry, at most [max] characters long.
  List<Widget> _messageLines(int max) => [
    const FormGap(),
    AppTextField(
      key: const ValueKey('course-message'),
      controller: _message,
      fieldKey: _messageField,
      label: context.l10n.sessionRequestMessage,
      helper: context.l10n.sessionRequestMessageHelp(max),
      maxLines: 4,
      minLines: 2,
      maxLength: max,
      keyboardType: TextInputType.multiline,
      textCapitalization: TextCapitalization.sentences,
    ),
  ];

  /// Every date of [course] still to come, under how many there are.
  List<Widget> _dateLines(SessionCourse course) => [
    const FormGap(),
    Text(
      context.l10n.courseDatesToCome(course.dates.length),
      key: const ValueKey('course-count'),
      style: Theme.of(context).textTheme.titleSmall,
    ),
    CourseDateLines(
      dates: course.dates,
      clock: CourseClock.of(context),
      places: true,
    ),
  ];

  /// What booking [course] means: why it cannot be booked, else what it costs, what is owed and until when it can be given
  /// up.
  List<Widget> _lines(SessionCourse course, bool asks) {
    final l10n = context.l10n;
    final clock = CourseClock.of(context);
    if (course.joined) {
      return [Text(l10n.courseJoined, key: const ValueKey('course-joined'))];
    }
    if (course.dates.isEmpty) {
      return [Text(l10n.courseNoneToCome, key: const ValueKey('course-none'))];
    }
    final owed = course.owedMinor;
    return [
      if (course.firstFullAt case final full?) ...[
        InlineBanner(
          key: const ValueKey('course-full'),
          icon: Icons.event_busy_outlined,
          text: l10n.refusalCourseDateFull(clock.day(full)),
        ),
        const FormGap.small(),
      ],
      if (course.priceMinor == 0)
        Text(l10n.courseFree, key: const ValueKey('course-free'))
      else ...[
        Text(
          l10n.coursePriceLine(coursePriceText(l10n, clock.format, course)),
          key: const ValueKey('course-price'),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        if (course.deductMinor > 0) ...[
          Text(
            l10n.courseDeducted(
              CourseClock.of(context)
                  .amount(course.deductMinor, course.currency),
            ),
            key: const ValueKey('course-deducted'),
          ),
          Text(
            owed > 0
                ? l10n.courseOwed(
                    CourseClock.of(context).amount(owed, course.currency),
                  )
                : l10n.courseCovered,
            key: const ValueKey('course-owed'),
          ),
        ],
        if (owed > 0) ...[
          const FormGap.small(),
          Text(l10n.courseOwedNote, key: const ValueKey('course-owed-note')),
          ?_deadline(course, clock),
        ],
      ],
      if (asks) ...[
        const FormGap.small(),
        Text(l10n.courseAskNote, key: const ValueKey('course-ask-note')),
      ],
    ];
  }

  /// Until when [course] can be given up without owing it; null while the rules are not read.
  Widget? _deadline(SessionCourse course, CourseClock clock) {
    final hours = ref.watch(
      courseCancelHoursProvider((
        workspaceId: widget.workspaceId,
        serviceId: course.serviceId,
      )),
    );
    if (hours == null) return null;
    final until = course.dates.first.startsAt.subtract(Duration(hours: hours));
    final passed = ref.watch(clockProvider).now().isAfter(until);
    return Text(
      passed
          ? context.l10n.courseCancelPassed(clock.when(until))
          : context.l10n.courseCancelUntil(clock.when(until)),
      key: const ValueKey('course-deadline'),
    );
  }

  /// Books [course] at the price shown; null once it is booked, else why not. After a refusal the course is read again, so
  /// that the open sheet shows the price and the places as they are now.
  Future<String?> _book(SessionCourse course) async {
    final outcome = await ref
        .read(sessionCourseCommandsProvider)
        .book(widget.workspaceId, course: course, memberId: widget.memberId);
    if (!mounted) return null;
    switch (outcome) {
      case CourseDone():
        AppSnack.success(context, context.l10n.courseBooked);
        refreshCourses(ref.invalidate, widget.workspaceId);
        return null;
      case CourseRefused(:final error):
        ref.invalidate(sessionCoursesProvider);
        return courseRefusedText(context, error);
      case CourseLost():
        // the same intent keeps its request id: pressing again asks for the first answer
        return context.l10n.sessionBookingLost;
    }
  }

  /// Sends the request for [course], with the message when the business takes one ([max]); null once it was sent.
  Future<String?> _ask(SessionCourse course, int max) async {
    final outcome = await ref
        .read(sessionJoinRequestCommandsProvider)
        .send(
          widget.workspaceId,
          sessionId: course.dates.first.sessionId,
          courseSeriesId: course.id,
          memberId: widget.memberId,
          message: max > 0 ? _message.text : '',
        );
    if (!mounted) return null;
    final l10n = context.l10n;
    switch (outcome) {
      case JoinCommandDone():
        AppSnack.success(context, l10n.sessionRequestSent);
        ref.invalidate(myJoinRequestsProvider(widget.workspaceId));
        refreshCourses(ref.invalidate, widget.workspaceId);
        return null;
      case JoinCommandRefused(:final error):
        ref.invalidate(sessionCoursesProvider);
        return knownRefusalText(l10n, error) ?? l10n.sessionBookingFailed;
      case JoinCommandLost():
        return l10n.sessionBookingLost;
    }
  }
}
