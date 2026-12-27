// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3635 (a walk-in) and #4356 (an appointment for a client) -- finding the client by name, or naming a new one. The
// search sends at least two letters and lists the names the server answers (the name only, and when the caller
// last had them), never a balance or a record. A new client is a name only; the server makes the accountless customer
// record when the command runs, never here, so a refused or abandoned command leaves nobody behind.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/people/already_here.dart';
import '../../../core/people/same_person.dart';
import '../../../core/state/keeps_shown_people.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/app_durations.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/form_kit.dart';
import '../domain/session_clients.dart';
import '../providers/session_booking_providers.dart' show sessionClientSearchProvider;

/// What the picker holds: the search, the client chosen, or a new client's name. Disposed by whoever made it.
class ClientPickerController extends ChangeNotifier {
  final query = TextEditingController();
  final firstName = TextEditingController();
  final lastName = TextEditingController();

  SessionClient? _chosen;
  bool _adding = false;

  /// The client chosen from the search; null while none is.
  SessionClient? get chosen => _chosen;

  /// A new client is being named.
  bool get adding => _adding;

  /// Who the command acts for; null while nothing names a client.
  ClientChoice? get choice => clientChoiceOf(
    chosen: _chosen,
    typed: _adding ? NewClientName(firstName: firstName.text, lastName: lastName.text) : null,
  );

  void choose(SessionClient client) {
    _chosen = client;
    _adding = false;
    notifyListeners();
  }

  /// Names a new client, starting from what was searched.
  void addNew() {
    _chosen = null;
    _adding = true;
    if (firstName.text.isEmpty && lastName.text.isEmpty) firstName.text = query.text.trim();
    notifyListeners();
  }

  /// Back to the search.
  void reset() {
    _chosen = null;
    _adding = false;
    notifyListeners();
  }

  @override
  void dispose() {
    query.dispose();
    firstName.dispose();
    lastName.dispose();
    super.dispose();
  }
}

/// How long the search waits after the last letter before it asks.
const Duration _searchPause = AppDurations.searchDebounce;

class SessionClientPicker extends ConsumerStatefulWidget {
  const SessionClientPicker({required this.workspaceId, required this.controller, this.offersNew = true, super.key});

  final String workspaceId;
  final ClientPickerController controller;

  /// Whether a client who is not there yet can be named here; false where the command takes an existing one only.
  final bool offersNew;

  @override
  ConsumerState<SessionClientPicker> createState() => _SessionClientPickerState();
}

class _SessionClientPickerState extends ConsumerState<SessionClientPicker> {
  /// The search the list answers: the field's text once it stopped changing.
  String _asked = '';
  Timer? _pause;

  @override
  void dispose() {
    _pause?.cancel();
    super.dispose();
  }

  void _typed(String text) {
    _pause?.cancel();
    _pause = Timer(_searchPause, () {
      if (mounted) setState(() => _asked = text.trim());
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) {
      final c = widget.controller;
      final l10n = context.l10n;
      if (c.chosen case final client?) {
        return ListTile(
          key: const ValueKey('client-chosen'),
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.person_outline),
          title: Text(l10n.sessionClientChosen(client.name)),
          trailing: TextButton(
            key: const ValueKey('client-change'),
            onPressed: c.reset,
            child: Text(l10n.sessionClientChange),
          ),
        );
      }
      if (c.adding) return _NewClient(workspaceId: widget.workspaceId, controller: c);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppTextField(
            controller: c.query,
            fieldKey: 'client',
            label: l10n.sessionClientSearch,
            helper: l10n.sessionClientSearchHint,
            autofillHints: const [AutofillHints.name],
            textCapitalization: TextCapitalization.words,
            prefixIcon: const Icon(Icons.search),
            onChanged: _typed,
          ),
          const FormGap.small(),
          if (_asked.length >= clientSearchMinLength) _Found(workspaceId: widget.workspaceId, query: _asked, controller: c),
          if (widget.offersNew)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                key: const ValueKey('client-new'),
                icon: const Icon(Icons.person_add_alt_outlined),
                label: Text(l10n.sessionClientNew),
                onPressed: c.addNew,
              ),
            ),
        ],
      );
    },
  );
}

class _Found extends ConsumerWidget {
  const _Found({required this.workspaceId, required this.query, required this.controller});

  final String workspaceId;
  final String query;
  final ClientPickerController controller;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = (workspaceId: workspaceId, query: query);
    final format = businessClockFormatOf(context);
    return AsyncReadBody<List<SessionClient>>.part(
      value: ref.watch(sessionClientSearchProvider(key)).shownRead(keep: ref.watch(keepsShownPeopleProvider)),
      onRetry: () => ref.invalidate(sessionClientSearchProvider(key)),
      data: (clients) => clients.isEmpty
          ? Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
              child: Text(context.l10n.sessionClientNone, key: const ValueKey('client-none')),
            )
          : Column(
              children: [
                for (final client in clients)
                  ListTile(
                    key: ValueKey('client-${client.memberId}'),
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.person_outline),
                    title: Text(client.name),
                    subtitle: switch (client.lastWithMe) {
                      final at? => Text(
                        context.l10n.sessionClientLastWithMe(format.dates(DateShape.weekdayDate).format(format.wall(at))),
                      ),
                      null => null,
                    },
                    onTap: () => controller.choose(client),
                  ),
              ],
            ),
    );
  }
}

/// The name of a client who is not there yet, and who of the business has it already: the one taken is chosen as from the
/// search. The two are never told apart here, for a name alone is all there is, and the record comes with the command.
class _NewClient extends StatefulWidget {
  const _NewClient({required this.workspaceId, required this.controller});

  final String workspaceId;
  final ClientPickerController controller;

  @override
  State<_NewClient> createState() => _NewClientState();
}

class _NewClientState extends State<_NewClient> {
  late final AlreadyHere _here;

  @override
  void initState() {
    super.initState();
    final c = widget.controller;
    _here = AlreadyHere.within(
      ProviderScope.containerOf(context, listen: false),
      workspaceId: widget.workspaceId,
      facts: () => PersonFacts(firstName: c.firstName.text, lastName: c.lastName.text, isPerson: true),
      take: _take,
    );
  }

  /// Chooses [hit], as the search would; null for a record nothing can be booked for.
  VoidCallback? _take(PersonHit hit) {
    const booked = {PersonHitKind.customer, PersonHitKind.client, PersonHitKind.member};
    if (!booked.contains(hit.kind) || hit.archived) return null;
    return () => widget.controller.choose(SessionClient(memberId: hit.id, name: hit.name));
  }

  @override
  void dispose() {
    _here.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final controller = widget.controller;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.sessionClientNew, style: Theme.of(context).textTheme.titleSmall),
        const FormGap.small(),
        AppTextField(
          controller: controller.firstName,
          fieldKey: 'clientFirstName',
          label: l10n.personalInfoFirstName,
          autofillHints: const [AutofillHints.givenName],
          textCapitalization: TextCapitalization.words,
        ),
        const FormGap(),
        AppTextField(
          controller: controller.lastName,
          fieldKey: 'clientLastName',
          label: l10n.billingCustomerLastName,
          autofillHints: const [AutofillHints.familyName],
          textCapitalization: TextCapitalization.words,
        ),
        AlreadyHereLines(_here),
        const FormGap.small(),
        Text(l10n.sessionClientNewNote, style: Theme.of(context).textTheme.bodySmall),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            key: const ValueKey('client-search-again'),
            onPressed: controller.reset,
            child: Text(l10n.sessionClientChange),
          ),
        ),
      ],
    );
  }
}
