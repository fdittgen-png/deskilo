// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/time/clock.dart';
import '../../../core/trace/refusal_text.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/adaptive/task_surface.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/form_choice_controls.dart' show AppChoice;
import '../../../core/ui/form_commit_controls.dart';
import '../../../core/ui/open_modal.dart';
import '../domain/session_booking.dart';
import '../providers/class_directory_provider.dart';
import '../providers/my_sessions_providers.dart';
import '../providers/session_booking_providers.dart';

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
  ClassDirectory get directory => ref.read(classDirectoryProvider(widget.workspace));

  @override
  void initState() {
    super.initState();
    unawaited(load());
  }

  Future<void> load() async {
    final next = await AsyncValue.guard(() => directory.read(offset, booking: widget.booking));
    // the failure is shown by the read body; here it is only traced
    if (next.error case final error?) {
      TraceLogger.instance.warn('sessions', 'the class directory read failed', error: error, stackTrace: next.stackTrace);
    }
    if (mounted) setState(() => feed = next);
  }

  void reload([int delta = 0]) {
    setState(() {
      offset += delta;
      feed = const AsyncLoading();
    });
    unawaited(load());
  }

  Future<void> send(Future<void> Function() command, {String? success}) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await command();
      if (!mounted) return;
      ref
        ..invalidate(upcomingSessionsProvider)
        ..invalidate(memberSessionBookingsProvider)
        ..invalidate(mySessionsComposerProvider);
      if (success != null) AppSnack.success(context, success);
    } on Object catch (error, st) {
      TraceLogger.instance.warn('sessions', 'a class directory command failed', error: error, stackTrace: st);
      if (mounted) AppSnack.error(context, knownRefusalText(context.l10n, error) ?? context.l10n.sessionBookingFailed);
    } finally {
      if (mounted) {
        busy = false;
        reload();
      }
    }
  }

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
    return ListView(
      key: ValueKey(offset),
      padding: AppSpacing.gutterAll,
      children: [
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
        if (data.items.isEmpty) Text(l.classDirectoryEmpty),
        for (final row in data.items.take(page)) item(row),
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
    final format = widget.workspace == null ? personalFormatOf(context) : appFormatOf(context);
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
    return switch (row.state) {
      SessionBookingState.booked => [
        Text(l.sessionBookingYouAreIn),
        TextButton(key: ValueKey('class-cancel-${row.id}'), onPressed: () => cancel(row), child: Text(l.sessionBookingCancel)),
      ],
      SessionBookingState.waiting => [Text(l.sessionBookingJoinedUnnumbered)],
      SessionBookingState.held => [Text(l.sessionBookingYouAreIn)],
      _ => [
        FilledButton(
          key: ValueKey('class-book-${row.id}'),
          onPressed: row.bookable
              ? () => send(() => directory.reserve(row.workspace, row.id, null), success: l.sessionBookingBooked)
              : null,
          child: Text(switch (row.state) {
            SessionBookingState.offered => l.sessionBookingTakePlace,
            _ when row.left == 0 => l.sessionBookingFull(0),
            _ => l.sessionBookingBook,
          }),
        ),
      ],
    };
  }

  Future<void> cancel(ClassListing row) async {
    final l = context.l10n;
    final deadline = row.deadline;
    final late = deadline != null && ref.read(clockProvider).now().isAfter(deadline);
    final yes = await showAppDialog<bool>(context: context, builder: (dialog) => AlertDialog(
      title: Text(late ? l.sessionBookingLateTitle : l.sessionBookingCancel),
      content: late ? Text(l.sessionBookingLateBody) : Text(row.service),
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
