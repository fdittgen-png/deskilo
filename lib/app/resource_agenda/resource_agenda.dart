// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/context_l10n.dart';
import '../../core/ui/app_sheet.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/providers/workspace_providers.dart';
import 'resource_agenda_panel.dart';

/// The day's reservations and classes of every resource, composed by the app: it reads the places of the
/// reservations and the rooms and classes of the sessions, so neither feature imports the other. The screens
/// that show it receive one of the builders below.
class ResourceAgenda extends ConsumerWidget {
  const ResourceAgenda(
    this.day, {
    super.key,
    this.compact = false,
    this.resource,
  });
  final DateTime day;
  final bool compact;
  final String? resource;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabled = ref.watch(enabledFeaturesSyncProvider);
    if (!enabled.contains(WorkspaceFeature.placeBooking)) {
      return const SizedBox.shrink();
    }
    void open() => unawaited(
      showAppSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => FractionallySizedBox(
          heightFactor: .82,
          child: ResourceAgendaPanel(day, resource),
        ),
      ),
    );
    if (compact) {
      return IconButton(
        key: const ValueKey('resource-agenda-open'),
        tooltip: context.l10n.resourceAgendaOpen,
        onPressed: open,
        icon: const Icon(Icons.meeting_room_outlined),
      );
    }
    return TextButton.icon(
      key: const ValueKey('resource-agenda-open-wide'),
      onPressed: open,
      icon: const Icon(Icons.meeting_room_outlined),
      label: Text(context.l10n.resourceAgendaOpenWide),
    );
  }
}

/// The labelled agenda button of a day, handed to the calendar hub.
Widget resourceAgendaFor(DateTime day) => ResourceAgenda(day);

/// The icon agenda button of a day, handed to the timetable.
Widget compactResourceAgendaFor(DateTime day) =>
    ResourceAgenda(day, compact: true);

/// The agenda button of a day opened on [resource], handed to the reserve screen.
Widget resourceAgendaOn(DateTime day, String? resource) =>
    ResourceAgenda(day, resource: resource);
