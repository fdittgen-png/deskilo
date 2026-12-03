// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3630 (studio S1) -- Master data › Rooms: the rooms the business gives its sessions in, each with the kind a service may ask
// for and the number of people it holds. Whoever manages the services adds one, changes it, and retires one no longer used
// (it stays on the sessions it held, and can be brought back). Nothing is deleted; every rule is the server's (1065).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/time/clock.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/adaptive/page_measures.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/kit/page_title.dart';
import '../../workspace/providers/workspace_providers.dart' show currentWorkspaceProvider;
import '../domain/session_resources.dart';
import '../providers/session_providers.dart';

class SessionRoomsScreen extends ConsumerWidget {
  const SessionRoomsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final workspace = ref.watch(currentWorkspaceProvider).value;
    return Scaffold(
      appBar: AppBar(title: PageTitle(l10n.sessionRoomsTitle)),
      floatingActionButton: workspace == null
          ? null
          : FloatingActionButton.extended(
              key: const ValueKey('session-room-add'),
              onPressed: () => _openRoom(context, ref, workspace.id, null),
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

/// The sheet of a room: its name, kind and capacity; saved as one write.
Future<void> _openRoom(BuildContext context, WidgetRef ref, String workspaceId, SessionRoom? room) async {
  final l10n = context.l10n;
  final repository = ref.read(sessionResourceRepositoryProvider);
  final fields = FormControllers({
    'roomName': room?.name ?? '',
    'roomKind': room?.kind ?? '',
    'roomCapacity': '${room?.capacity ?? 1}',
  });
  int? capacity() => int.tryParse(fields.text('roomCapacity').trim());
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
        final saved = await runGuarded(
          context,
          domain: 'sessions',
          message: 'session room save failed',
          errorText: l10n.sessionSaveFailed,
          action: () => repository.saveRoom(
            workspaceId,
            id: room?.id,
            name: fields.text('roomName').trim(),
            kind: fields.text('roomKind').trim(),
            capacity: capacity()!,
          ),
        );
        ref.invalidate(sessionRoomsProvider(workspaceId));
        return saved ? null : l10n.sessionSaveFailed;
      },
      builder: (context, refresh) => [
        AppTextField(
          key: const ValueKey('session-room-name'),
          controller: fields['roomName'],
          fieldKey: 'roomName',
          label: l10n.sessionRoomName,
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
        ),
      ],
    ),
  );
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
      final repository = ref.read(sessionResourceRepositoryProvider);
      final at = retired ? ref.read(clockProvider).now() : null;
      await runGuarded(
        context,
        domain: 'sessions',
        message: 'session room retire failed',
        errorText: l10n.sessionSaveFailed,
        action: () => repository.setRoomRetired(workspaceId, r.id, retiredAt: at),
      );
      ref.invalidate(sessionRoomsProvider(workspaceId));
    }

    String line(SessionRoom r) => l10n.sessionRoomCapacityLine(r.kind.isEmpty ? '—' : r.kind, r.capacity);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final r in active)
          Card(
            key: ValueKey('session-room-${r.id}'),
            child: ListTile(
              key: ValueKey('session-room-open-${r.id}'),
              title: Text(r.name),
              subtitle: Text(line(r)),
              onTap: () => _openRoom(context, ref, workspaceId, r),
              trailing: IconButton(
                key: ValueKey('session-room-retire-${r.id}'),
                tooltip: l10n.sessionRetire,
                icon: const Icon(Icons.archive_outlined),
                onPressed: () => retire(r, retired: true),
              ),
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
