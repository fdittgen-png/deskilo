// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3637 (studio S8) -- booking an appointment: the person picks a service, a practitioner or anyone, a day and one of the
// free times the server computes (1176), then confirms. The server decides every free time; a time taken meanwhile is
// refused with the next free times, offered here at once. An answer that never came is sent again with the same request
// (it is never booked twice). Times are the business's, on its clock. Opened to move an appointment ([moving]), it offers
// that appointment's service only and moves it to the time picked (1196); its deposit and price follow it.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/privacy/recording_providers.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/kit/page_bar.dart';
import '../../workspace/providers/workspace_providers.dart' show currentWorkspaceProvider, myMemberProvider;
import '../providers/session_booking_providers.dart';
import 'appointment_picker.dart';

/// The page that books an appointment for oneself, or moves one's own; the picker under its bar does the booking.
class AppointmentBookingScreen extends ConsumerWidget {
  const AppointmentBookingScreen({super.key, this.moving, this.serviceId});

  /// The query parameters that open it to move an appointment: the booking, and its service.
  static const moveQuery = 'move';
  static const serviceQuery = 'service';

  /// The booking moved to another time; null to book a new appointment.
  final String? moving;

  /// The service of the appointment moved: the only one offered while moving.
  final String? serviceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final workspaceId = ref.watch(currentWorkspaceProvider).value?.id;
    final memberId = ref.watch(myMemberProvider).value?.id;
    final services = workspaceId == null ? null : appointmentServicesProvider(workspaceId);
    return Scaffold(
      appBar: pageBar(
        context,
        title: moving == null ? l10n.appointmentTitle : l10n.appointmentMoveTitle,
        actions: [HelpDot(l10n.appointmentTitle, anchor: HelpAnchor.sessionAppointments)],
      ),
      body: workspaceId == null || services == null || memberId == null
          ? const SizedBox.shrink()
          : AsyncReadBody(
              value: ref.watch(services).shownRead(filming: ref.watch(recordingPrivacyProvider)),
              onRetry: () => ref.invalidate(services),
              data: (all) => switch ([for (final s in all) if (moving == null || s.id == serviceId) s]) {
                final services when services.isEmpty => Center(
                  child: Text(l10n.appointmentNoServices, key: const ValueKey('appointment-no-services')),
                ),
                final services => AppointmentPicker(
                  workspaceId: workspaceId,
                  services: services,
                  moving: moving,
                ),
              },
            ),
    );
  }
}
