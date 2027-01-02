// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3630 (studio S1) -- Master data › Practitioners: who gives the business's sessions, the lines the public page may show of
// them, and the services each one gives -- among those offered as a session. Whoever manages the services adds one, changes
// it, and retires one (it stays on the sessions it gave, and can be brought back). The public page shows a practitioner only
// once they agreed to it themselves, which is not set here; the member they are is linked in the sheet, apart from its Save
// (practitioner_account_field.dart). Their week
// and its dated exceptions are written in the same sheet (practitioner_hours_fields.dart), and so are its engagements
// (#4352, practitioner_engagements_fields.dart).
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/i18n/week_start.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/l10n/lexicon.dart';
import '../../../core/parties/roles_left_seam.dart';
import '../../../core/people/already_here.dart';
import '../../../core/people/same_person.dart';
import '../../../core/privacy/recording_providers.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/text/collation.dart';
import '../../../core/time/work_hours.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/form_choice_controls.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/kit/master_list_page.dart';
import '../../../l10n/app_localizations.dart';
import '../../money/domain/service_item.dart';
import '../../money/providers/money_providers.dart' show allServicesProvider;
import '../../workspace/domain/workspace_permission.dart';
import '../../workspace/providers/workspace_providers.dart' show currentWorkspaceProvider, myPermissionsProvider, readyWorkspaceContextProvider;
import '../application/session_refused.dart';
import '../application/session_resource_commands.dart';
import '../domain/session_resources.dart';
import '../providers/practitioner_record_cards.dart';
import '../providers/session_providers.dart';
import 'practitioner_account_field.dart';
import 'practitioner_engagements_fields.dart';
import 'practitioner_hours_fields.dart';
import 'session_engagements_waiting.dart';
import 'session_refused_text.dart';
import 'widgets/session_setup_grid.dart';

class SessionPractitionersScreen extends ConsumerWidget {
  const SessionPractitionersScreen({super.key});

  /// Opens the sheet of a new teacher for the [member] they are, their name filled in, and links the two once it is saved.
  static Future<void> openNew(
    BuildContext context,
    WidgetRef ref,
    String workspaceId, {
    required ({String id, String name}) member,
  }) => _Editor.open(context, ref, workspaceId, null, member: member);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final workspace = ref.watch(currentWorkspaceProvider).value;
    return MasterListPage(
      title: lexiconText(context, key: 'sessionPractitionersTitle', fallback: l10n.sessionPractitionersTitle),
      intro: l10n.sessionPractitionersSubtitle,
      actions: [HelpDot(l10n.sessionPractitionersTitle, anchor: HelpAnchor.sessionPractitioners)],
      create: ListNew(
        key: const ValueKey('session-practitioner-add'),
        label: l10n.sessionPractitionerAdd,
        onPressed: workspace == null ? null : () => _Editor.open(context, ref, workspace.id, null),
      ),
      table: workspace == null
          ? const SizedBox.shrink()
          : SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AsyncReadBody<List<SessionPractitioner>>.part(
                    // an invented name of before must never reach the sheet, nor a true one of before a filmed page
                    value: ref.watch(sessionPractitionersProvider(workspace.id)).settledRead,
                    onRetry: () => ref.invalidate(sessionPractitionersProvider(workspace.id)),
                    data: (all) => _Practitioners(workspaceId: workspace.id, all: all),
                  ),
                  // the sessions still to come whose engagement is to be chosen
                  SessionEngagementsWaiting(workspaceId: workspace.id),
                ],
              ),
            ),
    );
  }
}

/// The services a practitioner may give: those offered as a session, by name, and any they already give.
List<ServiceItem> _givable(List<ServiceItem> services, Set<String> held) =>
    [for (final s in services) if ((s.active && s.session.offered) || held.contains(s.id)) s]
      ..sort((a, b) => compareNames(a.name, b.name));

/// What the page does: the sheet of a practitioner, and the changes the cards make.
/// What the button of the sheet does: it saves the practitioner and, for a new one opened for a member, links the two. When
/// only the save went through, the next try sends the link alone, for the same id.
class _LinkAfterSave {
  _LinkAfterSave(this.workspaceId, this.member, this.commands, this.l10n);

  final String workspaceId;

  /// Whom the teacher is linked to; null when the sheet was opened for nobody, and the save is then all.
  final ({String id, String name})? member;
  final SessionResourceCommands commands;
  final AppLocalizations l10n;

  /// The id the save answered, while only the link is still to go through.
  String? _saved;

  /// Runs [save] unless it went through before, then the link; null once both did, else what the sheet says. [here] hears
  /// of the record once it is saved.
  Future<String?> run(
    ProviderContainer scope,
    Future<({String? id, SessionRefused<SessionResourceProblem>? refused})> Function() save, {
    AlreadyHere? here,
  }) async {
    if (_saved == null) {
      final (:id, :refused) = await save();
      scope.invalidate(sessionPractitionersProvider(workspaceId));
      if (refused != null) return sessionResourceRefusalText(l10n, refused, nameTaken: l10n.sessionPractitionerNameTaken);
      _saved = id;
      // the save does not wait for it, and stands whatever comes of it
      if (id != null) unawaited(here?.saved(PersonHitKind.teacher, id));
    }
    final (member, saved) = (this.member, _saved);
    if (member == null || saved == null) return null;
    final link = await commands.linkNewPractitioner(
      workspaceId,
      saved,
      among: scope.refresh(sessionPractitionersProvider(workspaceId).future),
      memberId: member.id,
    );
    scope.invalidate(sessionPractitionersProvider(workspaceId));
    return switch (link) {
      NewPractitionerLink.linked => null,
      NewPractitionerLink.ofAnother => l10n.personRoleTeacherOfAnother(member.name),
      NewPractitionerLink.open => l10n.personRoleTeacherNotLinked(member.name),
    };
  }
}

abstract final class _Editor {
  /// Says what the server refused, and reads the list again.
  static void done(BuildContext context, WidgetRef ref, String workspaceId, SessionRefused<SessionResourceProblem>? problem) {
    ref.invalidate(sessionPractitionersProvider(workspaceId));
    if (problem != null && context.mounted) {
      final l10n = context.l10n;
      AppSnack.error(context, sessionResourceRefusalText(l10n, problem, nameTaken: l10n.sessionPractitionerNameTaken));
    }
  }

  /// What keeps the sheet from being saved, by field.
  static Map<String, String> _problems(AppLocalizations l10n, FormControllers fields, PractitionerHoursDraft hours) => {
    if (fields.text('practitionerName').trim().isEmpty) 'practitionerName': l10n.sessionNameRequired,
    // each span says its own problem under it
    if (!hours.check()) 'practitionerHours': l10n.sessionHoursInvalid,
    if (_travelOf(fields) == null) 'practitionerTravel': l10n.sessionPractitionerTravelRange(SessionResourceLimits.travelMinutesMax),
  };

  /// The fields as [held] fills them; a new practitioner starts with the name [known] of the person they are,
  /// and with what was [typed] before they were chosen.
  static FormControllers _fieldsOf(SessionPractitioner? held, String? known, PractitionerDraft? typed) => FormControllers({
    'practitionerName': held?.displayName ?? known ?? '',
    'practitionerLines': held?.publicLines ?? typed?.publicLines ?? '',
    'practitionerTravel': '${held?.travelMinutes ?? typed?.travelMinutes ?? 0}',
  });

  /// The minutes between two places as typed, none for an empty field; null when they are more than the server takes.
  static int? _travelOf(FormControllers fields) {
    final typed = fields.text('practitionerTravel').trim();
    final minutes = typed.isEmpty ? 0 : int.tryParse(typed);
    return minutes == null || minutes > SessionResourceLimits.travelMinutesMax ? null : minutes;
  }

  /// How the sheet holds hours while they are written: by the opening hours of the business and the reader's week.
  static PractitionerHoursDraft Function(List<WeeklyHours> hours, [List<HoursException> exceptions]) _hoursDraftOf(
    BuildContext context,
    WidgetRef ref,
  ) {
    final calendar = ref.read(readyWorkspaceContextProvider)?.calendar;
    final firstDay = weekStartOf(appFormatOf(context));
    return (hours, [exceptions = const []]) => PractitionerHoursDraft(
      work: calendar?.workHours ?? WorkHours.defaults,
      openWeekdays: calendar?.openWeekdays ?? const [1, 2, 3, 4, 5, 6, 7],
      firstDay: firstDay,
      hours: hours,
      exceptions: exceptions,
    );
  }

  /// The sheet of a practitioner: the name shown, the public lines and the services given; saved as one write. A new one
  /// for a [member] opens with their name and is linked to them after the save. It shows who is here already: a teacher is
  /// opened instead, and a member gets the sheet for themselves, with what was [typed].
  static Future<void> open(
    BuildContext context,
    WidgetRef ref,
    String workspaceId,
    SessionPractitioner? held, {
    ({String id, String name})? member,
    PractitionerDraft? typed,
  }) async {
    final l10n = context.l10n;
    final commands = ref.read(sessionResourceCommandsProvider);
    final fields = _fieldsOf(held, member?.name, typed);
    final given = {...?held?.serviceIds ?? typed?.serviceIds};
    final hoursOf = _hoursDraftOf(context, ref);
    final hours = hoursOf(held?.hours ?? typed?.hours ?? const [], held?.exceptions ?? typed?.exceptions ?? const []);
    // the account is written apart from the sheet, which then saves over the revision that left
    var revision = held?.revision;
    final linking = _LinkAfterSave(workspaceId, member, commands, l10n);
    // #4352 -- the engagements the sheet ends and adds, saved with the practitioner
    final engagements = PractitionerEngagementsDraft(added: typed?.engagements.added ?? const []);
    // #4910 -- the sheet reads and saves through the app's providers, not the page under it, which may be built again.
    final scope = ProviderScope.containerOf(context, listen: false);
    PractitionerDraft entered() {
      final travel = _travelOf(fields);
      return PractitionerDraft(
        displayName: fields.text('practitionerName').trim(),
        publicLines: fields.text('practitionerLines').trim(),
        serviceIds: given,
        hours: hours.weekly,
        exceptions: hours.exceptions,
        travelMinutes: travel == (held?.travelMinutes ?? 0) ? null : travel,
        engagements: engagements.changes,
      );
    }

    // how the page goes on once the sheet is closed for somebody who is here
    Future<void> Function()? goOn;
    final here = held != null
        ? null
        : AlreadyHere.within(
            scope,
            workspaceId: workspaceId,
            about: member?.id,
            facts: () => PersonFacts(name: fields.text('practitionerName'), isPerson: true),
            take: (hit) =>
                member == null ? _with(context, ref, workspaceId, hit, entered, (next) => goOn = next) : null,
            leaves: true,
          );
    await showAppFormSheet(
      context,
      AppFormSheet(
        title: held == null ? l10n.sessionPractitionerNew : l10n.sessionPractitionerEdit,
        submitLabel: MaterialLocalizations.of(context).saveButtonLabel,
        submitKey: const ValueKey('session-practitioner-save'),
        onDispose: () {
          here?.dispose();
          fields.dispose();
          hours.dispose();
        },
        validate: () => _problems(l10n, fields, hours),
        onSubmit: () => linking.run(
          scope,
          here: here,
          () => commands.savePractitioner(workspaceId, entered(), id: held?.id, expectedRevision: revision),
        ),
        builder: (context, refresh) => [
          AppTextField(
            key: const ValueKey('session-practitioner-name'),
            controller: fields['practitionerName'],
            fieldKey: 'practitionerName',
            label: l10n.sessionPractitionerName,
            maxLength: SessionResourceLimits.nameMaxLength,
            autofocus: held == null,
          ),
          if (here != null) AlreadyHereLines(here),
          AppTextField(
            key: const ValueKey('session-practitioner-lines'),
            controller: fields['practitionerLines'],
            fieldKey: 'practitionerLines',
            label: l10n.sessionPractitionerPublicLines,
            helper: l10n.sessionPractitionerPublicLinesHint,
            maxLines: 3,
            maxLength: SessionResourceLimits.publicLinesMaxLength,
          ),
          ...PractitionerAccountField.inSheet(workspaceId, held, onSaved: (account) => revision = account.revision),
          const FormGap(),
          Text(l10n.sessionPractitionerServices, style: Theme.of(context).textTheme.titleSmall),
          const FormGap.small(),
          Consumer(
            builder: (context, ref, _) => AsyncReadBody<List<ServiceItem>>.part(
              value: ref.watch(allServicesProvider),
              onRetry: () => ref.invalidate(allServicesProvider),
              data: (services) {
                final givable = _givable(services, given);
                if (givable.isEmpty) {
                  return Text(l10n.sessionPractitionerNoOfferedServices, key: const ValueKey('session-practitioner-no-services'));
                }
                return AppFilterChips<String>(
                  choices: [
                    for (final s in givable)
                      AppChoice(value: s.id, label: s.name, key: ValueKey('session-practitioner-service-${s.id}')),
                  ],
                  selected: given,
                  onToggled: (id) {
                    given.contains(id) ? given.remove(id) : given.add(id);
                    refresh();
                  },
                );
              },
            ),
          ),
          PractitionerHoursFields(draft: hours),
          const FormGap(),
          AppTextField(
            key: const ValueKey('session-practitioner-travel'),
            controller: fields['practitionerTravel'],
            fieldKey: 'practitionerTravel',
            label: l10n.sessionPractitionerTravel,
            helper: l10n.sessionPractitionerTravelHint,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          ),
          PractitionerEngagementsFields(
            workspaceId: workspaceId,
            practitionerId: held?.id,
            draft: engagements,
            refresh: refresh,
            hoursOf: hoursOf,
            given: given,
          ),
          // #4690 -- what other features draw on a teacher's record (the business the teacher is)
          if (held != null)
            for (final card in scope.read(practitionerRecordCardsProvider)) card(workspaceId, held.id, held.displayName),
        ],
      ),
    );
    if (goOn case final next? when context.mounted) await next();
  }

  /// How the sheet of a new teacher goes on with [hit]: the teacher who is here is opened, and a member gets the sheet for
  /// themselves with what was [entered], each handed to [goOn] for when this one is closed; null for whom the reader cannot
  /// make a teacher.
  static VoidCallback? _with(
    BuildContext context,
    WidgetRef ref,
    String workspaceId,
    PersonHit hit,
    PractitionerDraft Function() entered,
    ValueChanged<Future<void> Function()> goOn,
  ) {
    switch (hit.kind) {
      case PersonHitKind.teacher:
        final all = ref.read(sessionPractitionersProvider(workspaceId)).settledRead;
        final teacher = switch (all) {
          AsyncData(:final value) => value.where((p) => p.id == hit.id && !p.retired).firstOrNull,
          _ => null,
        };
        return teacher == null ? null : () => goOn(() => open(context, ref, workspaceId, teacher));
      case PersonHitKind.member
          when !hit.roles.contains('teacher') &&
              ref.read(myPermissionsProvider).contains(WorkspacePermission.manageMembers):
        return () {
          // read before the sheet lets go of its fields
          final typed = entered();
          goOn(() => open(context, ref, workspaceId, null, member: (id: hit.id, name: hit.name), typed: typed));
        };
      default:
        return null;
    }
  }
}

class _Practitioners extends ConsumerWidget {
  const _Practitioners({required this.workspaceId, required this.all});

  final String workspaceId;
  final List<SessionPractitioner> all;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final filming = ref.watch(recordingPrivacyProvider);
    final active = [for (final p in all) if (!p.retired) p];
    final retired = [for (final p in all) if (p.retired) p];
    if (all.isEmpty) return Text(l10n.sessionPractitionersEmpty, key: const ValueKey('session-practitioners-none'));
    Future<void> retire(SessionPractitioner p, {required bool retired}) async {
      final member = retired ? p.memberId : null;
      final left = member == null
          ? null
          : ref.read(rolesLeftProvider)?.call(
              context,
              holder: (workspaceId: workspaceId, personId: member, name: p.displayName),
              ending: PersonRole.teacher,
              recordId: p.id,
            );
      if (left != null && !await left.ask()) return;
      if (!context.mounted) return;
      final problem =
          await ref.read(sessionResourceCommandsProvider).setPractitionerRetired(workspaceId, p.id, retired: retired);
      if (context.mounted) _Editor.done(context, ref, workspaceId, problem);
      if (problem == null) await left?.endTicked();
    }

    return SessionSetupGrid(
      active: [
        for (final p in active)
          Card(
            key: ValueKey('session-practitioner-${p.id}'),
            child: ListTile(
              key: ValueKey('session-practitioner-open-${p.id}'),
              title: Text(p.displayName),
              subtitle: Text(l10n.sessionPractitionerServiceCount(p.serviceIds.length)),
              // the sheet saves the name it shows: while the app is being filmed that one is invented
              onTap: filming ? null : () => _Editor.open(context, ref, workspaceId, p),
              trailing: IconButton(
                key: ValueKey('session-practitioner-retire-${p.id}'),
                tooltip: l10n.sessionRetire,
                icon: const Icon(Icons.archive_outlined),
                onPressed: () => retire(p, retired: true),
              ),
            ),
          ),
      ],
      retired: [
        for (final p in retired)
          Card(
            key: ValueKey('session-practitioner-${p.id}'),
            child: ListTile(
              title: Text(p.displayName),
              trailing: IconButton(
                key: ValueKey('session-practitioner-restore-${p.id}'),
                onPressed: () => retire(p, retired: false),
                tooltip: l10n.sessionRestore,
                icon: const Icon(Icons.unarchive_outlined),
              ),
            ),
          ),
      ],
    );
  }
}
