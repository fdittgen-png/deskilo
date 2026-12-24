// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which classes a business shows in Me: its own switch, its teachers' consents, and for each class who may see and book it.
// Every choice is saved the moment it changes; a refused one says why under it.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/trace/refusal_text.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/adaptive/task_surface.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/form_choice_controls.dart' show AppChoice;
import '../../../core/ui/form_commit_controls.dart';
import '../providers/class_directory_provider.dart';
import '../providers/my_sessions_providers.dart';
import '../providers/session_booking_providers.dart';
import 'class_card_facts.dart';
import 'class_day_chips.dart';
import 'class_filter_rows.dart';

/// Opens the publication of the classes of [workspace].
class ClassPublishingButton extends StatelessWidget {
  const ClassPublishingButton({required this.workspace, super.key});

  final String workspace;

  @override
  Widget build(BuildContext context) => IconButton(
    key: const ValueKey('publish-classes'),
    tooltip: context.l10n.classPublishInMe,
    onPressed: () => unawaited(
      showTask<void>(
        context,
        size: TaskSize.standard,
        builder: (_) => _ClassPublishing(workspace: workspace),
      ),
    ),
    icon: const Icon(Icons.publish_outlined),
  );
}

class _ClassPublishing extends ConsumerStatefulWidget {
  const _ClassPublishing({required this.workspace});

  final String workspace;

  @override
  ConsumerState<_ClassPublishing> createState() => _ClassPublishingState();
}

class _ClassPublishingState extends ConsumerState<_ClassPublishing> {
  /// The rows of one page; the server answers one more when there is another.
  static const _page = 50;

  int _offset = 0;
  AsyncValue<ClassFeed> _feed = const AsyncLoading();
  var _filter = ClassFilter.none;

  /// The day shown alone, as its chip names it; null shows every day of the page.
  DateTime? _day;

  /// How many reads were begun: only the last one may answer, for an earlier one may carry other names.
  int _reads = 0;

  ClassDirectory get _directory => ref.read(classDirectoryProvider(widget.workspace));

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final read = ++_reads;
    final next = await AsyncValue.guard(() => ref.read(classFeedReaderProvider(widget.workspace))(_offset));
    // the failure is shown by the read body; here it is only traced
    if (next.error case final error?) {
      TraceLogger.instance.warn(
        'sessions',
        'the classes to publish were not read',
        error: error,
        stackTrace: next.stackTrace,
      );
    }
    if (mounted && read == _reads) setState(() => _feed = next);
  }

  /// Reads the page [delta] rows on; 0 reads the same one again.
  void _reload([int delta = 0]) {
    setState(() {
      _offset += delta;
      _feed = const AsyncLoading();
    });
    unawaited(_load());
  }

  /// Saves a choice: null once it is saved, else why it was not. The page is then read again behind the controls.
  Future<String?> _publish(String kind, String? id, String value) async {
    final l10n = context.l10n;
    try {
      await _directory.publish(widget.workspace, kind, id, value);
      ref
        ..invalidate(upcomingSessionsProvider)
        ..invalidate(memberSessionBookingsProvider)
        ..invalidate(mySessionsComposerProvider);
      return null;
    } on Object catch (error, stack) {
      TraceLogger.instance.warn('sessions', 'a class publication failed', error: error, stackTrace: stack);
      return knownRefusalText(l10n, error) ?? l10n.sessionBookingFailed;
    } finally {
      if (mounted) unawaited(_load());
    }
  }

  @override
  Widget build(BuildContext context) {
    // filming starts or ends: the teachers are read again under the names shown now
    ref.listen(classFeedReaderProvider(widget.workspace), (_, _) => _reload());
    return Material(
      child: SafeArea(
        child: Column(
          children: [
            ListTile(
              leading: const CloseButton(),
              title: Text(context.l10n.classPublishInMe, style: Theme.of(context).textTheme.titleLarge),
              trailing: IconButton(
                key: const ValueKey('class-directory-refresh'),
                tooltip: context.l10n.biRefresh,
                icon: const Icon(Icons.refresh),
                onPressed: _reload,
              ),
            ),
            Expanded(
              child: AsyncReadBody<ClassFeed>(
                value: _feed,
                onRetry: _reload,
                retryKey: const ValueKey('class-directory-retry'),
                data: _list,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _list(ClassFeed feed) {
    final l10n = context.l10n, material = MaterialLocalizations.of(context), format = appFormatOf(context);
    final rows = feed.items.take(_page).toList();
    String serviceKey(ClassListing row) => row.serviceId ?? row.service;
    final choices = (
      services: classFilterChoices(rows, (row) => (key: serviceKey(row), label: row.service)),
      practitioners: classFilterChoicesOfEach(
        rows,
        (row) => [for (final (:id, :name) in row.teachers) (key: id, label: name)],
      ),
      levels: classFilterChoices(rows, (row) => (key: row.level ?? '', label: row.level ?? '')),
    );
    DateTime dayOf(ClassListing row) => DateUtils.dateOnly(format.wall(row.start));
    final days = [for (final row in rows) dayOf(row)];
    // a day chosen on another page, or whose classes are gone, narrows nothing
    final chosen = days.contains(_day) ? _day : null;
    final shown = [
      for (final row in rows)
        if (_filter.keeps(
              service: serviceKey(row),
              practitioners: row.teachers.map((teacher) => teacher.id),
              level: row.level,
            ) &&
            (chosen == null || dayOf(row) == chosen))
          row,
    ];
    return ListView(
      key: ValueKey(_offset),
      padding: AppSpacing.gutterAll,
      children: [
        AppCommitSwitchRow(
          key: const ValueKey('workspace-public-classes'),
          title: l10n.classWorkspacePublic,
          value: feed.enabled,
          onCommit: feed.configure ? (on) => _publish('workspace', null, on ? 'on' : 'off') : null,
        ),
        Text(l10n.classNeedsConsent),
        for (final teacher in feed.teachers)
          AppCommitSwitchRow(
            key: ValueKey('class-teacher-${teacher.id}'),
            title: l10n.classTeacherConsent,
            subtitle: teacher.name,
            value: teacher.enabled,
            onCommit: (on) => _publish('teacher', teacher.id, on ? 'on' : 'off'),
          ),
        ClassDayChips(
          key: const ValueKey('class-days'),
          days: days,
          selected: chosen,
          format: format,
          onChanged: (day) => setState(() => _day = day),
        ),
        ClassFilterRows(
          key: const ValueKey('class-filters-row'),
          choices: choices,
          filter: _filter,
          onChanged: (filter) => setState(() => _filter = filter),
        ),
        if (feed.items.isEmpty)
          Text(l10n.classDirectoryEmpty)
        else if (shown.isEmpty)
          Text(l10n.classFilterNone, key: const ValueKey('class-filter-none')),
        for (final row in shown) _class(row, format),
        OverflowBar(
          alignment: MainAxisAlignment.spaceBetween,
          children: [
            if (_offset > 0)
              TextButton(
                key: const ValueKey('class-directory-previous'),
                onPressed: () => _reload(-_page),
                child: Text(material.previousPageTooltip),
              ),
            if (feed.items.length > _page)
              TextButton(
                key: const ValueKey('class-directory-next'),
                onPressed: () => _reload(_page),
                child: Text(material.nextPageTooltip),
              ),
          ],
        ),
      ],
    );
  }

  Widget _class(ClassListing row, AppFormat format) {
    final l10n = context.l10n;
    String label(ClassAudience audience) => switch (audience) {
      ClassAudience.members => l10n.classAudienceMembers,
      ClassAudience.registered => l10n.classAudienceRegistered,
      ClassAudience.off || ClassAudience.unknown => l10n.classAudienceOff,
    };
    return Card(
      key: ValueKey('published-class-${row.id}'),
      child: Padding(
        padding: AppSpacing.smAll,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClassCardFacts(row: row, format: format),
            AppCommitChoiceChips<ClassAudience>(
              key: ValueKey('class-audience-${row.id}'),
              label: l10n.classAudienceLabel,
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
              onCommit: (option) => _publish('listing', row.id, option.wire),
            ),
          ],
        ),
      ),
    );
  }
}
