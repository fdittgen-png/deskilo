// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Booking for a client: the classes and the appointments offered, under two headings when there are both. A class leads
// to its coming dates, and a date to the sheet that adds the client. An appointment goes on where it always did: in the
// picker, and from a large window on in the grid by practitioner. On a phone a service opens as its own page (its id in
// the address), from a medium window on beside the list.
import 'dart:async' show unawaited;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/help/help_anchors.dart';
import '../../core/help/help_dot.dart';
import '../../core/l10n/context_l10n.dart';
import '../../core/navigation/routes.dart';
import '../../core/state/keeps_shown_people.dart';
import '../../core/state/settled_value.dart';
import '../../core/ui/adaptive/page_measure.dart';
import '../../core/ui/adaptive/window_class.dart';
import '../../core/ui/async_read_body.dart';
import '../../core/ui/kit/list_detail_scaffold.dart' show ListDetailMetrics;
import '../../core/ui/kit/page_bar.dart';
import '../../core/ui/loading_view.dart';
import '../../features/sessions/domain/appointments.dart';
import '../../features/sessions/domain/client_booking.dart';
import '../../features/sessions/presentation/appointment_picker.dart';
import '../../features/sessions/presentation/client_service_list.dart';
import '../../features/sessions/providers/client_booking_providers.dart';
import '../../features/workspace/presentation/business_board.dart';
import '../../features/workspace/providers/workspace_providers.dart';
import 'appointment_desk_board.dart';
import 'appointment_desk_panes.dart';

/// The page that books a client into a class or an appointment.
class BookForClientPage extends ConsumerStatefulWidget {
  const BookForClientPage({this.serviceId, super.key});

  /// The query parameter that names the service opened.
  static const serviceQuery = 'service';

  /// The class or the appointment the address opens; null for the list.
  final String? serviceId;

  @override
  ConsumerState<BookForClientPage> createState() => _BookForClientPageState();
}

class _BookForClientPageState extends ConsumerState<BookForClientPage> {
  /// The service shown beside the list; null until one is chosen.
  late String? _chosen = widget.serviceId;

  /// Opens [id]: beside the list where there is room, else as its own page.
  void _open(String id) {
    if (WindowClass.of(context).atLeast(WindowClass.medium)) return setState(() => _chosen = id);
    final page = Uri(path: Routes.sessionAppointmentForClient, queryParameters: {BookForClientPage.serviceQuery: id});
    unawaited(context.push(page.toString()));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final workspaceId = ref.watch(currentWorkspaceProvider).value?.id;
    final board = businessBoardOf(ref);
    return Scaffold(
      appBar: pageBar(
        context,
        title: l10n.appointmentForClientAction,
        actions: [HelpDot(l10n.appointmentForClientAction, anchor: HelpAnchor.sessionBookForClient)],
      ),
      body: workspaceId == null || board == null
          ? const LoadingView()
          : AsyncReadBody(
              value: ref.watch(clientBookingOptionsProvider(workspaceId)).shownRead(keep: ref.watch(keepsShownPeopleProvider)),
              onRetry: () => ref.invalidate(clientBookingOptionsProvider(workspaceId)),
              data: (options) => _body(context, workspaceId, board, options),
            ),
    );
  }

  Widget _body(BuildContext context, String workspaceId, BusinessBoard board, ClientBookingOptions options) {
    if (options.isEmpty) return const NoClientServices();
    final window = WindowClass.of(context);
    if (options.appointments.isNotEmpty && window.atLeast(WindowClass.large)) {
      return _grid(workspaceId, board, options);
    }
    // appointments only: nothing to choose between, the booking opens at once
    if (options.classes.isEmpty) return FormColumn(child: _picker(workspaceId, options.appointments, null));
    if (!window.atLeast(WindowClass.medium)) {
      return widget.serviceId == null
          ? ClientServiceList(options: options, onOpen: _open)
          : _service(workspaceId, options, widget.serviceId);
    }
    final list = ClientServiceList(options: options, selected: _chosen, onOpen: _open);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (window.atLeast(WindowClass.large)) SizedBox(width: ListDetailMetrics.pane, child: list) else Expanded(child: list),
        const VerticalDivider(),
        Expanded(child: FormColumn(child: _service(workspaceId, options, _chosen))),
      ],
    );
  }

  /// The desk: the appointments by practitioner, and beside them the classes and the services, or the dates of the class
  /// chosen; the panel that books an appointment takes their place while it is open.
  Widget _grid(String workspaceId, BusinessBoard board, ClientBookingOptions options) {
    final chosen = options.classes.where((c) => c.id == _chosen).firstOrNull;
    return AppointmentDeskBoard(
      workspaceId: workspaceId,
      board: board,
      services: options.appointments,
      first: options.appointments.where((s) => s.id == widget.serviceId).firstOrNull,
      aside: options.classes.isEmpty
          ? null
          : (context, book) => chosen != null
                ? AppointmentDeskPanel(
                    title: context.l10n.sessionBookingTitle,
                    onClose: () => setState(() => _chosen = null),
                    child: ClientClassDates(workspaceId: workspaceId, offered: chosen),
                  )
                : SizedBox(
                    width: ListDetailMetrics.pane,
                    child: ClientServiceList(
                      options: options,
                      onOpen: (id) => switch (options.appointments.where((s) => s.id == id).firstOrNull) {
                        final service? => book(service),
                        null => _open(id),
                      },
                    ),
                  ),
    );
  }

  /// What [id] opens: the booking of an appointment, or the coming dates of a class; with none named, the first class.
  Widget _service(String workspaceId, ClientBookingOptions options, String? id) {
    final appointment = options.appointments.where((s) => s.id == id).firstOrNull;
    if (appointment != null) return _picker(workspaceId, options.appointments, appointment);
    return ClientClassDates(
      workspaceId: workspaceId,
      offered: options.classes.where((c) => c.id == id).firstOrNull ?? options.classes.first,
    );
  }

  /// The booking of one of [services], started on [first] when one was chosen.
  Widget _picker(String workspaceId, List<AppointmentService> services, AppointmentService? first) => AppointmentPicker(
    key: ValueKey('client-appointment-${first?.id}'),
    workspaceId: workspaceId,
    services: [?first, for (final s in services) if (s.id != first?.id) s],
    forClient: true,
  );
}
