// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3637 (studio S8) -- the way from Classes to an appointment in a practitioner's free time: shown only while the
// business's appointments are on.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/providers/workspace_providers.dart' show enabledFeaturesSyncProvider;

class AppointmentBookButton extends ConsumerWidget {
  const AppointmentBookButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.sessionAppointments)) {
      return const SizedBox.shrink();
    }
    return IconButton(
      key: const ValueKey('appointment-open'),
      tooltip: context.l10n.appointmentTitle,
      icon: const Icon(Icons.event_available_outlined),
      onPressed: () => context.push(Routes.sessionAppointment),
    );
  }
}
