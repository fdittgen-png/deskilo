// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What stays when a role of a person ends: the list in the task that ends it, the task for a place that has none, and what
// is said when a role that was ticked could not be ended.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/failure/app_failure.dart';
import '../../core/l10n/context_l10n.dart';
import '../../core/parties/roles_left_seam.dart';
import '../../core/state/settled_value.dart';
import '../../core/ui/adaptive/task_choice.dart';
import '../../core/ui/adaptive/task_surface.dart';
import '../../core/ui/async_read_body.dart';
import '../../core/ui/form_choice_controls.dart';
import '../../core/ui/form_kit.dart';
import '../../core/ui/loading_view.dart';
import '../../features/members/providers/employment_providers.dart';
import '../../features/money/presentation/screens/money_view_data.dart';
import '../../features/sessions/providers/session_booking_providers.dart';
import '../../features/workspace/domain/workspace_permission.dart';
import '../../features/workspace/providers/workspace_providers.dart';
import 'person_roles.dart';
import 'role_endings.dart';

/// Starts the list of the roles that stay; what [rolesLeftProvider] gives in the app.
RolesLeft rolesLeftOf(BuildContext context, {required RoleHolder holder, required PersonRole ending, String? recordId}) =>
    _RolesLeft(
      ProviderScope.containerOf(context, listen: false),
      // the page may be gone when a role that was ticked fails: what is said then stands above whatever is open
      Navigator.of(context, rootNavigator: true),
      holder,
      ending,
      recordId,
    );

/// One ending with what was ticked in its list.
class _RolesLeft implements RolesLeft {
  _RolesLeft(this.scope, this.navigator, this.holder, this.ending, this.recordId);

  final ProviderContainer scope;
  final NavigatorState navigator;
  final RoleHolder holder;
  final PersonRole ending;
  final String? recordId;

  /// The roles to end too; a set, in the order the list gives them.
  final ticked = ValueNotifier<Set<RoleKept>>(const {});

  /// The person, once it is read who it is.
  PersonKey? get who => switch (holder.personId) {
    final id? => (workspaceId: holder.workspaceId, personId: id),
    null => null,
  };

  @override
  Widget section() => _RolesLeftSection(this);

  @override
  Future<bool> ask({String? explains}) async =>
      await showTask<bool>(
        navigator.context,
        size: TaskSize.short,
        sessionKey: ('end-role', holder.workspaceId, ending, recordId ?? holder.personId),
        builder: (_) => _EndRoleTask(this, explains),
      ) ??
      false;

  @override
  Future<void> endTicked() async {
    final person = who;
    if (person == null || ticked.value.isEmpty) return;
    final endings = RoleEndings(scope, person);
    final open = await _endAll(endings, ticked.value);
    if (open.isEmpty || !navigator.mounted) return;
    await showTask<void>(
      navigator.context,
      size: TaskSize.short,
      sessionKey: ('roles-not-ended', holder.workspaceId, holder.personId),
      builder: (_) => _NotEndedTask(holder.name, endings, open),
    );
  }
}

/// Ends each of [roles] by itself, one failure keeping none of the others back; gives those still open, with their answer.
Future<Map<RoleKept, CommandOutcome<void>>> _endAll(RoleEndings endings, Iterable<RoleKept> roles) async {
  final open = <RoleKept, CommandOutcome<void>>{};
  for (final role in PersonRole.values.where((r) => r != PersonRole.member).followedBy([PersonRole.member])) {
    for (final kept in roles.where((k) => k.role == role)) {
      final answer = await endings.end(kept);
      if (answer is! CommandDone) open[kept] = answer;
    }
  }
  return open;
}

/// What [kept] is called: the role, and the name of the record where it is not the one of the [person].
String _roleText(BuildContext context, RoleKept kept, String person) => switch (kept.role) {
  PersonRole.employed => context.l10n.personRoleEmployed,
  PersonRole.teacher => kept.name == person ? context.l10n.personRoleTeacher : context.l10n.memberRoleTeacher(kept.name),
  PersonRole.supplier => kept.name == person ? context.l10n.purchasesSupplier : context.l10n.memberRoleSupplier(kept.name),
  PersonRole.customer => context.l10n.personRoleCustomer,
  PersonRole.member => context.l10n.personRoleMember,
};

/// The roles that stay, each with a box to end it too where the reader may.
class _RolesLeftSection extends ConsumerWidget {
  const _RolesLeftSection(this.left);

  final _RolesLeft left;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final who = left.who;
    if (who == null) return Text(l10n.rolesLeftUnread, key: const ValueKey('roles-left-unread'));
    final roles = PersonRoles.watch(ref, who);
    final kept = rolesKept(roles, who.personId, ending: left.ending, recordId: left.recordId);
    if (kept.isEmpty && roles.reading) return const LoadingView();
    if (kept.isEmpty && roles.failed.isEmpty) return const SizedBox.shrink();
    final mayEnd = {for (final k in kept) if (_mayEnd(ref, roles, k)) k};
    return ValueListenableBuilder(
      valueListenable: left.ticked,
      builder: (context, ticked, _) => Column(
        key: const ValueKey('roles-left'),
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (kept.isNotEmpty) Text(l10n.rolesLeftLead(left.holder.name), style: Theme.of(context).textTheme.titleSmall),
          for (final k in kept) ..._row(context, k, ticked, mayEnd: mayEnd.contains(k)),
          if (mayEnd.isNotEmpty) Text(l10n.rolesLeftHint, style: Theme.of(context).textTheme.bodySmall),
          if (roles.failed.firstOrNull case (_, final error)?) ...[
            const FormGap.small(),
            Text(l10n.rolesLeftUnread, key: const ValueKey('roles-left-unread')),
            ReadFailureBanner(
              error: error,
              retryKey: const ValueKey('roles-left-retry'),
              onRetry: () {
                for (final (provider, _) in roles.failed) {
                  ref.invalidate(provider);
                }
              },
            ),
          ],
        ],
      ),
    );
  }

  /// The line of [k]: a box, or the name alone for who may not end it, and the classes a teacher still has.
  List<Widget> _row(BuildContext context, RoleKept k, Set<RoleKept> ticked, {required bool mayEnd}) => [
    if (mayEnd)
      AppCheckbox(
        key: ValueKey('roles-left-${k.role.name}'),
        title: _roleText(context, k, left.holder.name),
        value: ticked.contains(k),
        onChanged: (on) => left.ticked.value = on ? {...ticked, k} : ({...ticked}..remove(k)),
      )
    else
      ListTile(
        key: ValueKey('roles-left-${k.role.name}'),
        contentPadding: EdgeInsets.zero,
        title: Text(_roleText(context, k, left.holder.name)),
      ),
    if (k.role == PersonRole.teacher) _ClassesAhead(workspaceId: left.holder.workspaceId, teacherId: k.id),
  ];

  /// Whether the reader may end [k], by the right its own page asks for. Nobody ends an owner's membership, or their own.
  static bool _mayEnd(WidgetRef ref, PersonRoles roles, RoleKept k) => switch (k.role) {
    PersonRole.employed => roles.employment?.terms != null && ref.watch(changesEmploymentProvider),
    PersonRole.teacher => true, // the teachers are read by who keeps them
    PersonRole.supplier => MoneyViewData.mayManagePurchases(ref),
    PersonRole.customer => MoneyViewData.mayManageBillingCustomers(ref),
    PersonRole.member =>
      ref.watch(myPermissionsProvider).contains(WorkspacePermission.manageMembers) &&
          !(roles.member?.isOwner ?? true) &&
          ref.watch(myMemberProvider).settled?.id != k.id,
  };
}

/// How many classes the teacher [teacherId] still gives; nothing for none.
class _ClassesAhead extends ConsumerWidget {
  const _ClassesAhead({required this.workspaceId, required this.teacherId});

  final String workspaceId;
  final String teacherId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final read = ref.watch(upcomingSessionsProvider(workspaceId));
    final sessions = read.settled;
    if (sessions == null) {
      // #4414 kept: one line under the teacher; the classes are beside the point when a role ends
      return read.hasError ? Text(context.l10n.rolesLeftClassesUnread) : const SizedBox.shrink();
    }
    final count = sessions
        .where((s) => !s.appointment && (s.practitionerId == teacherId || s.leaders.any((l) => l.practitionerId == teacherId)))
        .length;
    if (count == 0) return const SizedBox.shrink();
    return Text(context.l10n.rolesLeftClasses(count), key: const ValueKey('roles-left-classes'));
  }
}

/// Asks before one role ends, for a place that has no task of its own. It waits until it is read what stays.
class _EndRoleTask extends ConsumerWidget {
  const _EndRoleTask(this.left, this.explains);

  final _RolesLeft left;
  final String? explains;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final who = left.who;
    final reading = who != null && PersonRoles.watch(ref, who).reading;
    return TaskChoice(
      key: const ValueKey('end-role'),
      title: l10n.roleEndTitle(left.holder.name, left.ending.name),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (explains case final text?) ...[Text(text), const FormGap()],
          left.section(),
        ],
      ),
      actions: [
        TextButton(
          key: const ValueKey('end-role-cancel'),
          onPressed: () => Navigator.of(context).maybePop(),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          key: const ValueKey('end-role-confirm'),
          onPressed: reading
              ? null
              : () {
                  TaskSession.maybeOf(context)?.completed();
                  Navigator.of(context).pop(true);
                },
          child: Text(l10n.roleEndConfirm),
        ),
      ],
    );
  }
}

/// Names the roles that should have ended and did not, and tries them again; what went through stays as it is.
class _NotEndedTask extends StatefulWidget {
  const _NotEndedTask(this.name, this.endings, this.open);

  final String name;
  final RoleEndings endings;
  final Map<RoleKept, CommandOutcome<void>> open;

  @override
  State<_NotEndedTask> createState() => _NotEndedTaskState();
}

class _NotEndedTaskState extends State<_NotEndedTask> {
  late Map<RoleKept, CommandOutcome<void>> _open = widget.open;
  bool _busy = false;

  /// Those to send again: what a validator decides was sent.
  Iterable<RoleKept> get _failed => _open.entries.where((e) => e.value is! CommandHeld).map((e) => e.key);

  /// Sends what failed again, and closes once nothing is open.
  Future<void> _again() async {
    setState(() => _busy = true);
    final waits = {for (final e in _open.entries) if (e.value is CommandHeld) e.key: e.value};
    final open = {...waits, ...await _endAll(widget.endings, _failed.toList())};
    if (!mounted) return;
    if (open.isEmpty) return Navigator.of(context).pop();
    setState(() {
      _open = open;
      _busy = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return TaskChoice(
      key: const ValueKey('roles-not-ended'),
      title: l10n.rolesLeftNotEnded,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_failed.isNotEmpty) Text(l10n.rolesLeftRetry),
          for (final MapEntry(key: kept, value: answer) in _open.entries)
            ListTile(
              key: ValueKey('roles-not-ended-${kept.role.name}'),
              contentPadding: EdgeInsets.zero,
              title: Text(_roleText(context, kept, widget.name)),
              subtitle: answer is CommandHeld ? Text(l10n.endMembershipWaits(widget.name)) : null,
            ),
        ],
      ),
      actions: [
        TextButton(
          key: const ValueKey('roles-not-ended-close'),
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: Text(l10n.commonClose),
        ),
        if (_failed.isNotEmpty)
          FilledButton(
            key: const ValueKey('roles-not-ended-retry'),
            onPressed: _busy ? null : _again,
            child: Text(l10n.billingCustomersRetry),
          ),
      ],
    );
  }
}
