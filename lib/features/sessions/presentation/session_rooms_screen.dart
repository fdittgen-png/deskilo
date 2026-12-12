// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3630 (studio S1) -- Master data › Rooms: the rooms the business gives its sessions in, each with the kind a service may ask
// for and the number of people it holds. Whoever manages the services adds one, changes it, and retires one no longer used
// (it stays on the sessions it held, and can be brought back). Nothing is deleted; every rule is the server's (1065).
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/devices/device_board.dart' show TillBoardPlace;
import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/adaptive/page_measures.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/dropdown_field.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/kit/page_back_button.dart';
import '../../../core/ui/kit/page_title.dart';
import '../../../l10n/app_localizations.dart';
import '../../workspace/providers/workspace_providers.dart' show currentWorkspaceProvider;
import '../application/session_refused.dart';
import '../application/session_resource_commands.dart';
import '../domain/session_resources.dart';
import '../providers/session_providers.dart';
import 'session_refused_text.dart';
import 'widgets/room_place_clashes.dart';

class SessionRoomsScreen extends ConsumerWidget {
  const SessionRoomsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final workspace = ref.watch(currentWorkspaceProvider).value;
    return Scaffold(
      appBar: AppBar(leading: PageBackButton.fallback(context),
        title: PageTitle(l10n.sessionRoomsTitle),
        actions: [HelpDot(l10n.sessionRoomsTitle, anchor: HelpAnchor.sessionRooms)],
      ),
      floatingActionButton: workspace == null
          ? null
          : FloatingActionButton.extended(
              key: const ValueKey('session-room-add'),
              onPressed: () => _Editor.open(context, ref, workspace.id, null),
              icon: const Icon(Icons.add),
              label: Text(l10n.sessionRoomAdd),
            ),
      body: workspace == null
          ? const SizedBox.shrink()
          : SingleChildScrollView(
              padding: AppSpacing.gutterAll,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: kFormColumnWidth),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(l10n.sessionRoomsSubtitle),
                      const FormGap(),
                      AsyncReadBody<List<SessionRoom>>.part(
                        value: ref.watch(sessionRoomsProvider(workspace.id)),
                        onRetry: () => ref.invalidate(sessionRoomsProvider(workspace.id)),
                        data: (all) => _Rooms(workspaceId: workspace.id, all: all),
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}


/// What the page does: the sheet of a room, and the changes the cards make.
abstract final class _Editor {
  /// Says what the server refused, and reads the list again.
  static void done(BuildContext context, WidgetRef ref, String workspaceId, SessionRefused<SessionResourceProblem>? problem) {
    ref.invalidate(sessionRoomsProvider(workspaceId));
    if (problem != null && context.mounted) {
      final l10n = context.l10n;
      AppSnack.error(context, sessionResourceRefusalText(l10n, problem, nameTaken: l10n.sessionRoomNameTaken));
    }
  }

  /// The sheet of a room: its name, kind and capacity; saved as one write.
  static Future<void> open(BuildContext context, WidgetRef ref, String workspaceId, SessionRoom? room) async {
    final l10n = context.l10n;
    final commands = ref.read(sessionResourceCommandsProvider);
    final fields = FormControllers({
      'roomName': room?.name ?? '',
      'roomKind': room?.kind ?? '',
      'roomCapacity': '${room?.capacity ?? 1}',
    });
    int? capacity() => int.tryParse(fields.text('roomCapacity').trim());
    // #4690 -- the offices, tables and levels of the floor plan this room may be, by level; none read (or none wired)
    // hides the choice
    var place = room?.place;
    final plan = await ref.read(sessionRoomPlacesProvider.future).catchError((Object _) => const <TillBoardPlace>[]);
    final places = [for (final p in plan) if (roomPlaceKinds.contains(p.kind)) p];
    if (!context.mounted) return;
    String wire(RoomPlace? p) => p == null ? '' : '${p.kind}:${p.id}';
    // #4910 -- the sheet reads and saves through the app's providers, not the page under it, which may be built again.
    final scope = ProviderScope.containerOf(context, listen: false);
    await showAppFormSheet(
      context,
      AppFormSheet(
        title: room == null ? l10n.sessionRoomNew : l10n.sessionRoomEdit,
        submitLabel: MaterialLocalizations.of(context).saveButtonLabel,
        submitKey: const ValueKey('session-room-save'),
        onDispose: fields.dispose,
        validate: () => {
          if (fields.text('roomName').trim().isEmpty) 'roomName': l10n.sessionNameRequired,
          if (capacity() case final c when c == null || c < 1 || c > SessionResourceLimits.maxCapacity)
            'roomCapacity': l10n.sessionRoomCapacityRange('${SessionResourceLimits.maxCapacity}'),
        },
        onSubmit: () async {
          final problem = await commands.saveRoom(
            workspaceId,
            id: room?.id,
            name: fields.text('roomName'),
            kind: fields.text('roomKind'),
            capacity: capacity()!,
            place: place,
          );
          scope.invalidate(sessionRoomsProvider(workspaceId));
          return problem == null
              ? null
              : sessionResourceRefusalText(l10n, problem, nameTaken: l10n.sessionRoomNameTaken);
        },
        builder: (context, refresh) => [
          AppTextField(
            key: const ValueKey('session-room-name'),
            controller: fields['roomName'],
            fieldKey: 'roomName',
            label: l10n.servicesName,
            maxLength: SessionResourceLimits.nameMaxLength,
            autofocus: room == null,
          ),
          AppTextField(
            key: const ValueKey('session-room-kind'),
            controller: fields['roomKind'],
            fieldKey: 'roomKind',
            label: l10n.sessionRoomKind,
            helper: l10n.sessionRoomKindHint,
            maxLength: SessionResourceLimits.kindMaxLength,
          ),
          AppTextField(
            key: const ValueKey('session-room-capacity'),
            controller: fields['roomCapacity'],
            fieldKey: 'roomCapacity',
            label: l10n.sessionRoomCapacity,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          ),
          if (places.isNotEmpty) ...[
            AppDropdownField<String>(
              key: const ValueKey('session-room-place'),
              label: l10n.sessionRoomPlace,
              value: wire(place),
              items: [
                ('', l10n.sessionRoomPlaceNone),
                for (final p in places) ('${p.kind}:${p.id}', p.label),
              ],
              onChanged: (v) {
                final chosen = places.where((p) => '${p.kind}:${p.id}' == v).firstOrNull;
                place = chosen == null ? null : (kind: chosen.kind, id: chosen.id);
                refresh();
              },
            ),
            if (place != null)
              Text(l10n.sessionRoomPlaceNotice, key: const ValueKey('session-room-place-notice'),
                  style: Theme.of(context).textTheme.bodySmall),
          ],
        ],
      ),
    );
  }
}

class _Rooms extends ConsumerWidget {
  const _Rooms({required this.workspaceId, required this.all});

  final String workspaceId;
  final List<SessionRoom> all;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final active = [for (final r in all) if (!r.retired) r];
    final retired = [for (final r in all) if (r.retired) r];
    if (all.isEmpty) return Text(l10n.sessionRoomsEmpty, key: const ValueKey('session-rooms-none'));
    Future<void> retire(SessionRoom r, {required bool retired}) async {
      final problem = await ref.read(sessionResourceCommandsProvider).setRoomRetired(workspaceId, r.id, retired: retired);
      if (context.mounted) _Editor.done(context, ref, workspaceId, problem);
    }

    String line(SessionRoom r) => l10n.sessionRoomCapacityLine(r.kind.isEmpty ? '—' : r.kind, r.capacity);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final r in active)
          Card(
            key: ValueKey('session-room-${r.id}'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ListTile(
                  key: ValueKey('session-room-open-${r.id}'),
                  title: Text(r.name),
                  subtitle: Text(line(r)),
                  onTap: () => _Editor.open(context, ref, workspaceId, r),
                  trailing: IconButton(
                    key: ValueKey('session-room-retire-${r.id}'),
                    tooltip: l10n.sessionRetire,
                    icon: const Icon(Icons.archive_outlined),
                    onPressed: () => retire(r, retired: true),
                  ),
                ),
                // #4719 the bookings of its place that meet its classes, to move or cancel
                if (r.place != null) RoomPlaceClashes(workspaceId: workspaceId, roomId: r.id),
              ],
            ),
          ),
        if (retired.isNotEmpty) ...[
          const FormGap.large(),
          Text(l10n.sessionRetiredSection, style: Theme.of(context).textTheme.titleSmall),
          const FormGap.small(),
          for (final r in retired)
            Card(
              key: ValueKey('session-room-${r.id}'),
              child: ListTile(
                title: Text(r.name),
                subtitle: Text(line(r)),
                trailing: TextButton(
                  key: ValueKey('session-room-restore-${r.id}'),
                  onPressed: () => retire(r, retired: false),
                  child: Text(l10n.sessionRestore),
                ),
              ),
            ),
        ],
      ],
    );
  }
}
