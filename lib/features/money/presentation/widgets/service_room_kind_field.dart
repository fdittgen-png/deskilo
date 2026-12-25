// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The kind of room a service needs, chosen from the business's list, and the sentence that no room in use has it. The
// sentence stands in the sheet and on the service in the list, with a button to choose another kind.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/listed_name_field.dart';
import '../../../../core/ui/open_modal.dart';
import '../../domain/service_item.dart';
import '../../domain/service_room_kinds.dart';
import '../../providers/service_room_kinds_provider.dart';

/// The choice of the kind, kept in [kind]; empty for any room.
class ServiceRoomKindField extends ConsumerWidget {
  const ServiceRoomKindField({super.key, required this.workspaceId, required this.kind, required this.facts});

  final String workspaceId;
  final TextEditingController kind;

  /// What the sheet says of the session at that moment.
  final ServiceSessionFacts Function() facts;

  /// Takes the kind chosen among those a room in use has.
  Future<void> _choose(BuildContext context, ServiceRoomKinds kinds) async {
    final chosen = await showAppDialog<String>(context: context, builder: (_) => ServiceRoomKindDialog(kinds: kinds));
    if (chosen != null && context.mounted) kind.text = chosen;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => AsyncReadBody<ServiceRoomKinds>.part(
    value: ref.watch(serviceRoomKindsProvider(workspaceId)),
    onRetry: () => ref.invalidate(serviceRoomKindsProvider(workspaceId)),
    retryKey: const ValueKey('services-room-kinds-retry'),
    data: (kinds) {
      final l10n = context.l10n;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListedNameField(
            dropdownKey: const ValueKey('services-room-kind'),
            newKey: const ValueKey('services-room-kind-new'),
            label: l10n.servicesRoomKind,
            controller: kind,
            names: kinds.listed,
            noneLabel: l10n.roomKindAny,
            newLabel: l10n.roomKindNew,
            maxLength: ServiceSessionFacts.labelMaxLength,
          ),
          ValueListenableBuilder(
            valueListenable: kind,
            builder: (context, _, _) => ServiceRoomKindNotice(
              unmet: roomKindUnmet(facts(), kinds),
              onChoose: () => _choose(context, kinds),
            ),
          ),
        ],
      );
    },
  );
}

/// The sentence that no room has the kind a service needs, with **Choose a room kind**; nothing when [unmet] is null.
class ServiceRoomKindNotice extends StatelessWidget {
  const ServiceRoomKindNotice({super.key, required this.unmet, required this.onChoose, this.name});

  /// The service, where the sentence stands apart from it.
  final String? name;

  final RoomKindUnmet? unmet;
  final VoidCallback onChoose;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = switch (unmet) {
      RoomKindUnmet.appointment => l10n.serviceRoomKindUnmetAppointment,
      RoomKindUnmet.klass => l10n.serviceRoomKindUnmetClass,
      null => null,
    };
    if (text == null) return const SizedBox.shrink();
    return Column(
      key: const ValueKey('service-room-kind-unmet'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: AppSpacing.sm),
        if (name case final service?) Text(service, style: Theme.of(context).textTheme.titleSmall),
        Text(text, style: TextStyle(color: Theme.of(context).colorScheme.error)),
        TextButton(
          key: const ValueKey('service-room-kind-choose'),
          onPressed: onChoose,
          child: Text(l10n.serviceRoomKindChoose),
        ),
      ],
    );
  }
}

/// The kinds a room in use has, and any room: what a service without a room can ask for instead.
class ServiceRoomKindDialog extends StatelessWidget {
  const ServiceRoomKindDialog({super.key, required this.kinds});

  final ServiceRoomKinds kinds;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return SimpleDialog(
      title: Text(l10n.serviceRoomKindChoose),
      children: [
        for (final k in ['', ...kinds.listed.where((k) => kinds.inUse.any((used) => sameListedName(used, k)))])
          SimpleDialogOption(
            key: ValueKey('service-room-kind-choice-$k'),
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl, vertical: AppSpacing.md),
            onPressed: () => Navigator.of(context).pop(k),
            child: Text(k.isEmpty ? l10n.roomKindAny : k),
          ),
      ],
    );
  }
}
