// SPDX-License-Identifier: AGPL-3.0-or-later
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
import '../providers/class_directory_provider.dart';
import '../providers/my_sessions_providers.dart';
import '../providers/session_booking_providers.dart';
import 'class_words.dart';

Future<void> openClassBooking(BuildContext context, String booking, String title) async {
  await showTask<void>(
    context,
    size: TaskSize.standard,
    builder: (_) => _Directory(workspace: null, title: title, booking: booking),
  );
}

class ClassDirectoryButton extends StatelessWidget {
  const ClassDirectoryButton({this.workspace, this.onClosed, super.key});
  final VoidCallback? onClosed;

  final String? workspace;

  @override
  Widget build(BuildContext context) {
    final title = workspace == null ? context.l10n.sessionBookingTitle : ClassWords(context).publish;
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
  late Future<ClassRow> result;
  ClassDirectory get directory => ref.read(classDirectoryProvider(widget.workspace));

  @override
  void initState() {
    super.initState();
    result = load();
  }

  Future<ClassRow> load() async => directory.read(offset, booking: widget.booking);

  void reload([int delta = 0]) => setState(() {
    offset += delta;
    result = load();
  });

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

  @override
  Widget build(BuildContext context) {
    final words = ClassWords(context);
    final ws = widget.workspace;
    final material = MaterialLocalizations.of(context);
    return Material(
      child: SafeArea(
        child: Column(children: [
          ListTile(
            leading: const CloseButton(),
            title: Text(widget.title, style: Theme.of(context).textTheme.titleLarge),
            trailing: IconButton(tooltip: context.l10n.biRefresh, icon: const Icon(Icons.refresh),
                onPressed: busy ? null : reload),
          ),
          if (busy) const LinearProgressIndicator(),
          Expanded(child: FutureBuilder<ClassRow>(
            future: result,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
              final data = snapshot.data;
              if (data == null) {
                return Center(child: TextButton(onPressed: reload, child: Text(context.l10n.commonRetry)));
              }
              final items = (data['items'] as List).cast<ClassRow>();
              return AbsorbPointer(
                absorbing: busy,
                child: ListView(
                  key: ValueKey(offset),
                  padding: AppSpacing.gutterAll,
                  children: [
                    if (ws != null) ...[
                      SwitchListTile(
                        key: const ValueKey('workspace-public-classes'),
                        title: Text(words.workspace),
                        value: data['enabled'] == true,
                        onChanged: data['configure'] == true
                            ? (v) => send(() => directory.publish(ws, 'workspace', null, v ? 'on' : 'off'))
                            : null,
                      ),
                      Text(words.needsConsent),
                    ],
                    for (final t in (data['teachers'] as List).cast<ClassRow>())
                      SwitchListTile(
                        key: ValueKey('class-teacher-${t['id']}'),
                        title: Text(words.consent),
                        subtitle: Text(t['name'] as String),
                        value: t['enabled'] == true,
                        onChanged: (v) => send(() => directory.publish(t['workspace'] as String, 'teacher',
                            t['id'] as String, v ? 'on' : 'off')),
                      ),
                    if (items.isEmpty) Text(words.empty),
                    for (final row in items.take(page)) item(row, words),
                    Wrap(alignment: WrapAlignment.spaceBetween, children: [
                      if (offset > 0) TextButton(onPressed: () => reload(-page), child: Text(material.previousPageTooltip)),
                      if (items.length > page) TextButton(onPressed: () => reload(page), child: Text(material.nextPageTooltip)),
                    ]),
                  ],
                ),
              );
            },
          )),
        ]),
      ),
    );
  }

  Widget item(ClassRow row, ClassWords words) {
    final l = context.l10n;
    final format = widget.workspace == null ? personalFormatOf(context) : appFormatOf(context);
    final id = row['id'] as String;
    final ws = row['workspace'] as String;
    final left = row['left'] as int;
    final start = DateTime.parse(row['start'] as String);
    final end = DateTime.parse(row['end'] as String);
    final price = row['price'] as int? ?? 0;
    final open = row['public'] == true;
    final audience = row['audience'];
    return Card(
      key: ValueKey('published-class-$id'),
      child: Padding(
        padding: AppSpacing.smAll,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(row['service'] as String, style: Theme.of(context).textTheme.titleMedium),
          Text([row['name'], row['teacher']].whereType<String>().join(' · ')),
          Text('${format.datesAndTime(DateShape.weekdayDate, start)} – ${format.time(end)}'),
          Text('${l.sessionBookingPlacesLeft(left)} · ${l.sessionRoomCapacity} ${row['capacity']}'),
          if (price > 0) Text('${format.money(price, currency: row['currency'] as String?)} · ${words.paid}'),
          if (widget.workspace != null)
            Wrap(spacing: AppSpacing.sm, children: [
              for (final option in {'off': words.off, 'members': words.members, 'registered': words.registered}.entries)
                ChoiceChip(
                  key: ValueKey('class-$id-${option.key}'),
                  label: Text(option.value),
                  selected: (audience == 'registered' && !open ? 'members' : audience) == option.key,
                  onSelected: option.key == 'registered' && !open ? null :
                      (_) => send(() => directory.publish(ws, 'listing', id, option.key)),
                ),
            ])
          else if (row['state'] == 'booked') ...[
            Text(l.sessionBookingYouAreIn),
            TextButton(key: ValueKey('class-cancel-$id'), onPressed: () => cancel(row), child: Text(l.sessionBookingCancel)),
          ] else if (row['state'] == 'waiting')
            Text(l.sessionBookingJoinedUnnumbered)
          else if (row['state'] == 'held')
            Text(l.sessionBookingYouAreIn)
          else
            FilledButton(
              key: ValueKey('class-book-$id'),
              onPressed: left == 0 && row['state'] != 'offered' ? null :
                  () => send(() => directory.reserve(ws, id, null), success: l.sessionBookingBooked),
              child: Text(row['state'] == 'offered' ? l.sessionBookingTakePlace : left == 0 ? l.sessionBookingFull(0) : l.sessionBookingBook),
            ),
        ]),
      ),
    );
  }

  Future<void> cancel(ClassRow row) async {
    final l = context.l10n;
    final deadline = DateTime.tryParse(row['deadline'] as String? ?? '');
    final late = deadline != null && ref.read(clockProvider).now().isAfter(deadline);
    final yes = await showDialog<bool>(context: context, builder: (dialog) => AlertDialog(
      title: Text(late ? l.sessionBookingLateTitle : l.sessionBookingCancel),
      content: late ? Text(l.sessionBookingLateBody) : Text(row['service'] as String),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialog, false), child: Text(l.sessionBookingKeep)),
        FilledButton(onPressed: () => Navigator.pop(dialog, true), child: Text(l.sessionBookingCancel)),
      ],
    ));
    if (yes == true && mounted) {
      await send(() => directory.reserve(row['workspace'] as String, row['id'] as String, row['booking'] as String));
    }
  }
}
