// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3637 (studio S8) -- the way from Classes to an appointment in a practitioner's free time: shown only while the
// business's appointments are on. #4356 -- and the way from Roster to an appointment booked for a client: shown to whoever
// books for their own clients or for any practitioner.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/ui/kit/bottom_action_bar.dart';
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/domain/workspace_permission.dart';
import '../../workspace/providers/workspace_providers.dart' show enabledFeaturesSyncProvider, myPermissionsProvider;
import '../providers/session_booking_providers.dart' show appointmentServicesProvider;

/// Whether the business [workspaceId] gives appointments a person can book now: they are on, and a service is offered so.
bool givesAppointments(WidgetRef ref, String workspaceId) =>
    ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.sessionAppointments) &&
    (ref.watch(appointmentServicesProvider(workspaceId)).settled ?? const []).isNotEmpty;

/// The main action of the page to book on, in words under the thumb: an appointment in a practitioner's free time.
class AppointmentBookButton extends StatelessWidget {
  const AppointmentBookButton({super.key});

  @override
  Widget build(BuildContext context) => BottomActionBar(
    actions: [
      FilledButton.icon(
        key: const ValueKey('appointment-open'),
        icon: const Icon(Icons.event_available_outlined),
        label: Text(context.l10n.appointmentTitle),
        onPressed: () => context.push(Routes.sessionAppointment),
      ),
    ],
  );
}

/// #4356 -- whether [permissions] book an appointment for a client: one's own clients, or any practitioner's (the server
/// decides with whom).
bool mayBookForClient(Set<WorkspacePermission> permissions) =>
    permissions.contains(WorkspacePermission.bookOwnAppointments) || mayBookClassForClient(permissions);

/// Whether [permissions] book a client into a class: whoever books for anyone (the server checks it again).
bool mayBookClassForClient(Set<WorkspacePermission> permissions) =>
    permissions.contains(WorkspacePermission.manageReservations) ||
    permissions.contains(WorkspacePermission.manageServices);

/// Whether the reader can book for a client now: an appointment while the appointments are on, a class for whoever books
/// for anyone.
bool offersBookingForClient(WidgetRef ref) {
  final held = ref.watch(myPermissionsProvider);
  return mayBookClassForClient(held) ||
      ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.sessionAppointments) && mayBookForClient(held);
}

/// The way from Roster to booking for a client: an appointment while the appointments are on, a class for whoever books
/// for anyone, also with the appointments off.
class AppointmentForClientButton extends ConsumerWidget {
  const AppointmentForClientButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!offersBookingForClient(ref)) return const SizedBox.shrink();
    return IconButton(
      key: const ValueKey('appointment-for-client'),
      tooltip: context.l10n.appointmentForClientAction,
      icon: const Icon(Icons.person_add_alt_1_outlined),
      onPressed: () => context.push(Routes.sessionAppointmentForClient),
    );
  }
}
