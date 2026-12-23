// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A class joined on request refuses a booking with "send a request": in the business the app works in, the refusal
// offers to open the class on Classes, where the request is sent.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/files/file_delivery.dart';
import '../../../core/files/file_delivery_notice.dart';
import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/privacy/recording_providers.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/time/clock.dart';
import '../../../core/trace/refusal_text.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/adaptive/task_surface.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/form_choice_controls.dart' show AppChoice;
import '../../../core/ui/form_commit_controls.dart';
import '../../../core/ui/inline_banner.dart';
import '../../../core/ui/open_modal.dart';
import '../../workspace/providers/workspace_providers.dart' show currentWorkspaceProvider;
import '../application/session_join_request_commands.dart' show refusedForRequest;
import '../application/session_refusal_reads.dart' show courseToBookOf;
import '../domain/class_calendar_file.dart';
import '../domain/session_booking.dart';
import '../providers/class_directory_provider.dart';
import '../providers/my_sessions_providers.dart';
import '../providers/session_booking_providers.dart';
import 'bought_passes_card.dart';
import 'class_booked_dialog.dart';
import 'class_buy_dialog.dart';
import 'class_day_chips.dart';
import 'class_filter_rows.dart';

class ClassDirectoryButton extends StatelessWidget {
  const ClassDirectoryButton({this.workspace, this.onClosed, super.key});
  final VoidCallback? onClosed;

  final String? workspace;

  @override
  Widget build(BuildContext context) {
    final title = workspace == null ? context.l10n.sessionBookingTitle : context.l10n.classPublishInMe;
    Future<void> open() async {
      await showTask<void>(
      context,
      size: TaskSize.standard,
      builder: (_) => _Directory(workspace: workspace, title: title),
      );
      if (context.mounted) onClosed?.call();
    }
    return workspace == null
        ? TextButton.icon(key: const ValueKey('discover-classes'), onPressed: open,
            icon: const Icon(Icons.event_available_outlined), label: Text(title))
        : IconButton(key: const ValueKey('publish-classes'), tooltip: title,
            onPressed: open, icon: const Icon(Icons.publish_outlined));
  }
}

/// The class directory itself, with its own close and refresh row: the workspace opens it in a task window, Me in its
/// peek (#4921). [workspace] null is the person's directory of classes to book; [booking] opens on that booking.
Widget classDirectoryBody({required String? workspace, required String title, String? booking}) =>
    _Directory(workspace: workspace, title: title, booking: booking);

class _Directory extends ConsumerStatefulWidget {
  const _Directory({required this.workspace, required this.title, this.booking});
  final String? booking;
  final String? workspace;
  final String title;

  @override
  ConsumerState<_Directory> createState() => _DirectoryState();
}

class _DirectoryState extends ConsumerState<_Directory> {
  static const page = 50;
  int offset = 0;
  bool busy = false;
  AsyncValue<ClassFeed> feed = const AsyncLoading();
  ClassFilter filter = ClassFilter.none;

  /// The day shown alone, as its chip names it; null shows every day of the page.
  DateTime? day;
  /// How many reads were begun: only the last one may answer.
  int _reads = 0;
  /// The last refusal that has a way on: what it says, and the action that opens Classes at its [session]. It stands in
  /// this window, because a snack bar lies on the page below, where the window covers its action.
  ({String session, String text, String label, VoidCallback go})? wayOn;
  ClassDirectory get directory => ref.read(classDirectoryProvider(widget.workspace));

  @override
  void initState() {
    super.initState();
    unawaited(load());
  }

  /// Reads the page; an answer that comes after a later read was begun is dropped, for it may carry other names.
  Future<void> load() async {
    final read = ++_reads;
    final next = await AsyncValue.guard(() => ref.read(classFeedReaderProvider(widget.workspace))(offset, booking: widget.booking));
    // the failure is shown by the read body; here it is only traced
    if (next.error case final error?) {
      TraceLogger.instance.warn('sessions', 'the class directory read failed', error: error, stackTrace: next.stackTrace);
    }
    if (mounted && read == _reads) setState(() => feed = next);
  }

  /// Reads the page [delta] rows on (0: the same page again), whatever was sent or bought before, and frees the
  /// actions; done once the page has answered, so what follows reads the server's answer.
  Future<void> reload([int delta = 0]) async {
    setState(() {
      offset += delta;
      busy = false;
      feed = const AsyncLoading();
    });
    await load();
  }

  /// Closes this window, then opens Classes at [session]: the page would otherwise open underneath it.
  void leaveFor(GoRouter router, String session) {
    unawaited(Navigator.of(context).maybePop());
    router.go(Uri(path: Routes.sessionBooking, queryParameters: {'session': session}).toString());
  }

  /// Sends [command], then reads the page again; true when the command was done. A booking of [row] refused because
  /// the class takes requests offers to ask to join it on Classes, where the business is the one the app works in.
  Future<bool> send(Future<void> Function() command, {String? success, ClassListing? row}) async {
    if (busy) return false;
    setState(() {
      busy = true;
      wayOn = null;
    });
    var done = false;
    try {
      await command();
      done = true;
      if (!mounted) return done;
      ref
        ..invalidate(upcomingSessionsProvider)
        ..invalidate(memberSessionBookingsProvider)
        ..invalidate(mySessionsComposerProvider);
      if (success != null) AppSnack.success(context, success);
    } on Object catch (error, st) {
      TraceLogger.instance.warn('sessions', 'a class directory command failed', error: error, stackTrace: st);
      if (mounted) {
        final l = context.l10n;
        final router = GoRouter.maybeOf(context);
        // asked for, or booked with its course: both are done on Classes, at this session
        final course = courseToBookOf(error) != null;
        final leads = row != null && router != null && (course || refusedForRequest(error)) &&
            row.workspace == ref.read(currentWorkspaceProvider).value?.id;
        final text = knownRefusalText(l, error) ?? l.sessionBookingFailed;
        if (leads) {
          // drawn by the reload that follows every command
          wayOn = (
            session: row.id,
            text: text,
            label: course ? l.courseLook : l.sessionRequestAsk,
            go: () => leaveFor(router, row.id),
          );
        } else {
          AppSnack.error(context, text);
        }
      }
    } finally {
      if (mounted) await reload();
    }
    return done;
  }

  /// #3634 -- books [row]; once booked, the confirmation names the business, the time in its zone and the free
  /// cancellation, read back from the page (the server's answer, never the row tapped).
  Future<void> book(ClassListing row) async {
    if (!await send(() => directory.reserve(row.workspace, row.id, null), row: row) || !mounted) return;
    await confirmBooked(row);
  }

  /// Tells what the page now says of [row] once it was booked: the confirmation with its calendar file, or a word for
  /// a place on the waiting list.
  Future<void> confirmBooked(ClassListing row) async {
    final l = context.l10n;
    final now = feed.value?.items.where((r) => r.id == row.id).firstOrNull;
    if (now == null || now.state != SessionBookingState.booked) {
      AppSnack.success(
        context,
        now?.state == SessionBookingState.waiting ? l.sessionBookingJoinedUnnumbered : l.sessionBookingBooked,
      );
      return;
    }
    await showAppDialog<void>(
      context: context,
      builder: (dialog) => ClassBookedDialog(row: now, format: format, onCalendar: () => unawaited(addToCalendar(now))),
    );
  }

  /// Opens the purchase of a place in [row]: its pass, or the purchase pending for it. The page is read again when the
  /// dialog closes, since the place may now be held, booked or let go; a class booked from there is confirmed as one
  /// booked here.
  Future<void> buy(ClassListing row) async {
    final router = GoRouter.maybeOf(context);
    final outcome = await showAppDialog<ClassBuyOutcome>(
      context: context,
      builder: (dialog) => ClassBuyDialog(
        directory: directory,
        row: row,
        format: format,
        now: ref.read(clockProvider).now,
        // the person's invoices of that business, where the payment path pays the purchase's invoice
        onPay: (_) => router?.push('${Routes.accountActivity}?workspace=${row.workspace}'),
      ),
    );
    if (!mounted) return;
    ref
      ..invalidate(upcomingSessionsProvider)
      ..invalidate(memberSessionBookingsProvider)
      ..invalidate(mySessionsComposerProvider);
    await reload();
    if (outcome != null && mounted) await confirmBooked(row);
  }

  /// #3634 -- the booked [row] as a calendar file, handed out the way this platform can.
  Future<void> addToCalendar(ClassListing row) async {
    final file = classCalendarFile(row, now: ref.read(clockProvider).now());
    if (file == null) return;
    final delivery = await deliverFile(context, ref, bytes: utf8.encode(file.text), fileName: file.fileName);
    if (mounted) announceFileDelivery(context, delivery);
  }

  AppFormat get format => widget.workspace == null ? personalFormatOf(context) : appFormatOf(context);

  /// #5000 -- a publication choice saves the moment it changes (the kit's committing controls): null when it was
  /// saved, else the refusal shown under the control. The page is then read again behind the controls.
  Future<String?> publish(String workspace, String kind, String? id, String value) async {
    final l = context.l10n;
    try {
      await directory.publish(workspace, kind, id, value);
      ref
        ..invalidate(upcomingSessionsProvider)
        ..invalidate(memberSessionBookingsProvider)
        ..invalidate(mySessionsComposerProvider);
      return null;
    } on Object catch (error, st) {
      TraceLogger.instance.warn('sessions', 'a class publication failed', error: error, stackTrace: st);
      return knownRefusalText(l, error) ?? l.sessionBookingFailed;
    } finally {
      if (mounted) unawaited(load());
    }
  }

  @override
  Widget build(BuildContext context) {
    // the page holds what it read: it reads again under the names of the new mode
    ref.listen(recordingPrivacyProvider, (_, _) => unawaited(reload()));
    return Material(
      child: SafeArea(
        child: Column(children: [
          ListTile(
            leading: const CloseButton(),
            title: Text(widget.title, style: Theme.of(context).textTheme.titleLarge),
            trailing: IconButton(key: const ValueKey('class-directory-refresh'), tooltip: context.l10n.biRefresh,
                icon: const Icon(Icons.refresh), onPressed: busy ? null : reload),
          ),
          if (busy) const LinearProgressIndicator(),
          if (wayOn case final way?)
            Padding(
              padding: AppSpacing.gutterAll,
              child: InlineBanner(
                key: const ValueKey('class-way-on'),
                icon: Icons.info_outline,
                text: way.text,
                actionLabel: way.label,
                actionKey: ValueKey('class-ask-${way.session}'),
                onAction: way.go,
              ),
            ),
          Expanded(child: AsyncReadBody<ClassFeed>(
            value: feed,
            onRetry: reload,
            retryKey: const ValueKey('class-directory-retry'),
            data: (data) => AbsorbPointer(absorbing: busy, child: list(data)),
          )),
        ]),
      ),
    );
  }

  Widget list(ClassFeed data) {
    final material = MaterialLocalizations.of(context);
    final l = context.l10n;
    final ws = widget.workspace;
    final rows = data.items.take(page).toList();
    // #3634 -- the service, the teacher (only one named) and the level narrow the classes of the page
    String serviceKey(ClassListing r) => r.serviceId ?? r.service;
    final choices = (
      services: classFilterChoices(rows, (r) => (key: serviceKey(r), label: r.service)),
      practitioners: classFilterChoices(rows, (r) => (key: r.practitioner ?? '', label: r.teacher ?? '')),
      levels: classFilterChoices(rows, (r) => (key: r.level ?? '', label: r.level ?? '')),
    );
    // the day a class is listed under is the day its card shows
    DateTime dayOf(ClassListing r) => DateUtils.dateOnly(format.wall(r.start));
    final days = [for (final r in rows) dayOf(r)];
    // a day chosen on another page, or whose classes are gone, narrows nothing
    final chosenDay = days.contains(day) ? day : null;
    final shown = rows
        .where((r) => filter.keeps(service: serviceKey(r), practitioner: r.practitioner, level: r.level))
        .where((r) => chosenDay == null || dayOf(r) == chosenDay)
        .toList();
    return ListView(
      key: ValueKey(offset),
      padding: AppSpacing.gutterAll,
      children: [
        // the person's own directory is where someone who is no member finds what they bought
        if (ws == null && offset == 0) const BoughtPassesCard(workspace: null),
        if (ws != null) ...[
          AppCommitSwitchRow(
            key: const ValueKey('workspace-public-classes'),
            title: l.classWorkspacePublic,
            value: data.enabled,
            onCommit: data.configure ? (v) => publish(ws, 'workspace', null, v ? 'on' : 'off') : null,
          ),
          Text(l.classNeedsConsent),
        ],
        for (final t in data.teachers)
          AppCommitSwitchRow(
            key: ValueKey('class-teacher-${t.id}'),
            title: l.classTeacherConsent,
            subtitle: t.name,
            value: t.enabled,
            onCommit: (v) => publish(t.workspace, 'teacher', t.id, v ? 'on' : 'off'),
          ),
        ClassDayChips(key: const ValueKey('class-days'), days: days, selected: chosenDay, format: format,
            onChanged: (d) => setState(() => day = d)),
        ClassFilterRows(key: const ValueKey('class-filters-row'), choices: choices, filter: filter, onChanged: (f) => setState(() => filter = f)),
        if (data.items.isEmpty) Text(l.classDirectoryEmpty)
        else if (shown.isEmpty) Text(l.classFilterNone, key: const ValueKey('class-filter-none')),
        for (final row in shown) item(row),
        Wrap(alignment: WrapAlignment.spaceBetween, children: [
          if (offset > 0) TextButton(key: const ValueKey('class-directory-previous'),
              onPressed: () => reload(-page), child: Text(material.previousPageTooltip)),
          if (data.items.length > page) TextButton(key: const ValueKey('class-directory-next'),
              onPressed: () => reload(page), child: Text(material.nextPageTooltip)),
        ]),
      ],
    );
  }

  Widget item(ClassListing row) {
    final l = context.l10n;
    final format = this.format;
    return Card(
      key: ValueKey('published-class-${row.id}'),
      child: Padding(
        padding: AppSpacing.smAll,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(row.service, style: Theme.of(context).textTheme.titleMedium),
          Text([row.name, row.teacher].whereType<String>().join(' · ')),
          Text('${format.datesAndTime(DateShape.weekdayDate, row.start)} – ${format.time(row.end)}'),
          Text('${l.sessionBookingPlacesLeft(row.left)} · ${l.sessionRoomCapacity} ${row.capacity}'),
          if (row.price > 0) Text('${format.money(row.price, currency: row.currency)} · ${l.classRequiresPass}'),
          if (widget.workspace != null) audience(row) else ...booking(row),
        ]),
      ),
    );
  }

  Widget audience(ClassListing row) {
    final l = context.l10n;
    String label(ClassAudience a) => switch (a) {
      ClassAudience.members => l.classAudienceMembers,
      ClassAudience.registered => l.classAudienceRegistered,
      ClassAudience.off || ClassAudience.unknown => l.classAudienceOff,
    };
    return AppCommitChoiceChips<ClassAudience>(
      key: ValueKey('class-audience-${row.id}'),
      label: l.classAudienceLabel,
      selected: row.shownAudience,
      choices: [
        for (final option in ClassAudience.choices)
          AppChoice(
            value: option,
            label: label(option),
            key: ValueKey('class-${row.id}-${option.wire}'),
            enabled: option != ClassAudience.registered || row.public,
          ),
      ],
      onCommit: (option) => publish(row.workspace, 'listing', row.id, option.wire),
    );
  }

  List<Widget> booking(ClassListing row) {
    final l = context.l10n;
    // #4951 -- the short word on each act, the class it acts on (what, when, where, who gives it) for a screen reader
    final spoken = [row.service, classBookedWords(context, format, row).when, ?row.name, ?row.teacher].join(', ');
    Text named(String word) => Text(word, semanticsLabel: l.sessionActOn(word, spoken));
    return switch (row.state) {
      SessionBookingState.booked => [
        Text(l.sessionBookingYouAreIn),
        Wrap(children: [
          TextButton(key: ValueKey('class-cancel-${row.id}'), onPressed: () => cancel(row), child: named(l.sessionBookingCancel)),
          TextButton.icon(key: ValueKey('class-calendar-${row.id}'), onPressed: () => unawaited(addToCalendar(row)),
              icon: const Icon(Icons.event_available_outlined), label: named(l.classAddToCalendar)),
        ]),
      ],
      SessionBookingState.waiting => [Text(l.sessionBookingJoinedUnnumbered)],
      // a place held while its pass is paid: the purchase is read again from the server and resumed or released there
      SessionBookingState.held => [
        Text(l.classBuyPending),
        TextButton(key: ValueKey('class-buy-resume-${row.id}'), onPressed: () => unawaited(buy(row)),
            child: named(l.classBuyResume)),
      ],
      _ => [
        Wrap(spacing: AppSpacing.sm, children: [
          FilledButton(
            key: ValueKey('class-book-${row.id}'),
            onPressed: row.bookable
                ? () => unawaited(book(row))
                : null,
            child: named(switch (row.state) {
              SessionBookingState.offered => l.sessionBookingTakePlace,
              _ when row.left == 0 => l.sessionBookingFull(0),
              _ => l.sessionBookingBook,
            }),
          ),
          // a priced class: Book uses what the person holds, Buy sells a pass that pays for it and holds the place
          if (row.price > 0 && row.left > 0 && row.state != SessionBookingState.offered)
            OutlinedButton(key: ValueKey('class-buy-${row.id}'), onPressed: () => unawaited(buy(row)),
                child: named(l.classBuyAction)),
        ]),
      ],
    };
  }

  Future<void> cancel(ClassListing row) async {
    final l = context.l10n;
    final deadline = row.deadline;
    final late = deadline != null && ref.read(clockProvider).now().isAfter(deadline);
    final yes = await showAppDialog<bool>(context: context, builder: (dialog) => AlertDialog(
      title: Text(late ? l.sessionBookingLateTitle : l.sessionBookingCancel),
      // #3634 -- the class, the business it is booked with and its day in that business's zone, before anything changes
      content: Text([
        if (late) l.sessionBookingLateBody,
        [row.service, ?row.name].join(' · '),
        classBookedWords(context, format, row).when,
      ].join('\n'), key: const ValueKey('class-cancel-what')),
      actions: [
        TextButton(key: const ValueKey('class-cancel-keep'), onPressed: () => Navigator.pop(dialog, false),
            child: Text(l.sessionBookingKeep)),
        FilledButton(key: const ValueKey('class-cancel-confirm'), onPressed: () => Navigator.pop(dialog, true),
            child: Text(l.sessionBookingCancel)),
      ],
    ));
    if (yes == true && mounted) {
      await send(() => directory.reserve(row.workspace, row.id, row.booking));
    }
  }
}
