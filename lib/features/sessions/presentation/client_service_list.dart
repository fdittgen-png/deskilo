// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the desk may book for a client: the classes and the appointments, under two headings when there are both; the
// coming dates of one class, each leading to the sheet that adds the client; and what is said when nothing is offered.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/form_kit.dart';
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/domain/workspace_permission.dart';
import '../../workspace/providers/workspace_providers.dart' show enabledFeaturesSyncProvider, myPermissionsProvider;
import '../domain/client_booking.dart';
import 'client_place_lines.dart' show clientDateText;
import 'session_add_client_sheet.dart';
import 'session_leader_words.dart';

/// The classes and the appointments of [options]; a tap opens one.
class ClientServiceList extends StatelessWidget {
  const ClientServiceList({required this.options, required this.onOpen, this.selected, super.key});

  final ClientBookingOptions options;

  /// The service shown beside the list; null when none is.
  final String? selected;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final headed = options.appointments.isNotEmpty && options.classes.isNotEmpty;
    return ListView(
      key: const ValueKey('client-services'),
      padding: AppSpacing.gutterAll,
      children: [
        if (headed) _heading(context, l10n.sessionBookingTitle, 'client-services-classes'),
        for (final c in options.classes) _row(c.id, c.name, l10n.clientClassDates(c.dates.length)),
        if (headed) ...[
          const FormGap(),
          _heading(context, l10n.featureSessionAppointmentsTitle, 'client-services-appointments'),
        ],
        for (final a in options.appointments)
          _row(a.id, a.name, [for (final p in a.practitioners) p.name].join(', ')),
      ],
    );
  }

  Widget _heading(BuildContext context, String text, String key) => Semantics(
    header: true,
    child: Text(text, key: ValueKey(key), style: Theme.of(context).textTheme.titleSmall),
  );

  /// The row of the service [id], with [caption] under its [name].
  Widget _row(String id, String name, String caption) => ListTile(
    key: ValueKey('client-service-$id'),
    title: Text(name),
    subtitle: caption.isEmpty ? null : Text(caption),
    trailing: const Icon(Icons.chevron_right),
    selected: id == selected,
    onTap: () => onOpen(id),
  );
}

/// The coming dates of [offered]: day and time, who leads it, places taken. A date opens the sheet that adds the client.
class ClientClassDates extends StatelessWidget {
  const ClientClassDates({required this.workspaceId, required this.offered, super.key});

  final String workspaceId;
  final ClientClass offered;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = businessClockFormatOf(context);
    return ListView(
      key: ValueKey('client-class-${offered.id}'),
      padding: AppSpacing.gutterAll,
      children: [
        Text(offered.name, style: Theme.of(context).textTheme.titleMedium),
        const FormGap.small(),
        if (offered.dates.isEmpty) Text(l10n.clientClassNoDates, key: const ValueKey('client-class-no-dates')),
        for (final d in offered.dates)
          ListTile(
            key: ValueKey('client-date-${d.sessionId}'),
            leading: const Icon(Icons.event_outlined),
            title: Text(clientDateText(format, d.startsAt)),
            subtitle: Text([
              if (d.leaderNames.isNotEmpty) leaderNamesJoined(l10n, d.leaderNames),
              l10n.clientClassTaken(d.taken, d.capacity),
            ].join(' · ')),
            onTap: () => showAddClientSheet(context, workspaceId: workspaceId, sessionId: d.sessionId),
          ),
      ],
    );
  }
}

/// Said when no service can be booked for a client, with the way to make one for whoever may.
class NoClientServices extends ConsumerWidget {
  const NoClientServices({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final mayCreate =
        ref.watch(myPermissionsProvider).contains(WorkspacePermission.manageServices) &&
        ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.services);
    return Center(
      child: Padding(
        padding: AppSpacing.gutterAll,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l10n.clientServicesNone, key: const ValueKey('appointment-no-services'), textAlign: TextAlign.center),
            if (mayCreate) ...[
              const FormGap(),
              FilledButton.tonal(
                key: const ValueKey('client-services-new'),
                onPressed: () => context.push(Routes.services),
                child: Text(l10n.servicesNew),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
