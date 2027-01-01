// SPDX-License-Identifier: AGPL-3.0-or-later
//
// On the page of a member and on the record of a customer: the way to join it with a second record of the same person or
// company, for whoever manages both the members and the customers, and a line for each record that went into it.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/help/help_anchors.dart';
import '../../core/help/help_dot.dart';
import '../../core/i18n/app_format.dart';
import '../../core/i18n/format_controller.dart';
import '../../core/l10n/context_l10n.dart';
import '../../core/navigation/feature_sheets.dart';
import '../../core/navigation/routes.dart';
import '../../core/parties/record_joining.dart';
import '../../core/privacy/recording_providers.dart';
import '../../core/realtime/saved_to.dart';
import '../../core/state/keeps_shown_people.dart';
import '../../core/state/settled_value.dart';
import '../../core/ui/app_snack.dart';
import '../../core/ui/async_read_body.dart';
import '../../core/ui/form_kit.dart';
import '../../features/money/domain/billing_customer.dart';
import '../../features/money/providers/billing_customer_providers.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/domain/workspace_permission.dart';
import '../../features/workspace/providers/workspace_providers.dart';
import '../person_roles/person_roles.dart' show PersonKey, PersonRoles;
import 'record_join_task.dart';
import 'record_join_words.dart';
import 'record_joining_providers.dart';
import 'record_separate_task.dart';

/// The joinings of the record [who]; [customer] is set on the record of a customer.
class RecordJoiningSection extends ConsumerWidget {
  const RecordJoiningSection({required this.who, this.customer, super.key});

  final PersonKey who;
  final BillingParty? customer;

  /// Joins this record, called [name], with another one, says once what moved, and opens the record that stays.
  Future<void> _join(BuildContext context, WidgetRef ref, String name) async {
    final done = await showRecordJoin(context, workspaceId: who.workspaceId, id: who.personId, name: name);
    if (done == null || !context.mounted) return;
    unawaited(savedTo(ref, recordJoinTables));
    final l10n = context.l10n;
    final moved = recordJoinMovesText(l10n, done.joined.effect.moves);
    AppSnack.success(context, l10n.recordJoinDone(done.goes, done.stays, moved));
    if (done.joined.stays != who.personId) await _open(context, ref, done.joined.stays);
  }

  /// Opens the record [id]: beside the customers when this one is read there, else on the page of the member it is.
  Future<void> _open(BuildContext context, WidgetRef ref, String id) async {
    final parties = ref.read(billingCustomersWithOneTimeProvider(who.workspaceId)).settled;
    final isMember = ref.read(workspaceMembersProvider).settled?.withCustomers.any((m) => m.id == id) ?? false;
    if (customer != null && (parties?.any((p) => p.subjectId == id) ?? false)) {
      context.go(Routes.moneyCustomer(id));
    } else if (isMember) {
      await openMemberProfile(context, ref, memberId: id);
    } else {
      await context.push(Routes.moneyCustomer(id));
    }
  }

  /// Takes [joining] back after asking; [name] is the record that went.
  Future<void> _separate(BuildContext context, WidgetRef ref, RecordJoining joining, String name) async {
    final done = await showRecordSeparate(context, workspaceId: who.workspaceId, joining: joining, name: name);
    if (!done || !context.mounted) return;
    unawaited(savedTo(ref, recordJoinTables));
    AppSnack.success(context, context.l10n.recordSeparated(name));
  }

  /// Whether the reader, who has [rights], may join this record with another one and take a joining back.
  bool _mayChange(WidgetRef ref, Set<WorkspacePermission> rights) =>
      rights.contains(WorkspacePermission.manageBillingCustomers) &&
      // names are invented while the app is filmed: nobody is joined by one
      !ref.watch(recordingPrivacyProvider) &&
      // somebody else decides about a person's own record
      ref.watch(myMemberProvider).settled?.id != who.personId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rights = ref.watch(myPermissionsProvider);
    final on = ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.billingCustomers);
    if (!on || !rights.contains(WorkspacePermission.manageMembers)) return const SizedBox.shrink();
    final member = ref.watch(workspaceMembersProvider).settled?.where((m) => m.id == who.personId).firstOrNull;
    if (member?.isKiosk ?? false) return const SizedBox.shrink();
    // the roles stand above and grow line by line: the button below them comes once it will not move under the finger
    if (PersonRoles.watch(ref, who).reading) return const SizedBox.shrink();
    final l10n = context.l10n;
    final list = openRecordJoiningsProvider(who.workspaceId);
    final read = ref.watch(list);
    final joinings = read.settled ?? const <RecordJoining>[]; // empty-ok: a failed read is said below
    final named = ref.watch(memberNamesProvider).shownRead(keep: ref.watch(keepsShownPeopleProvider));
    final names = named.settled ?? const <String, String>{}; // empty-ok: a record without a name is named by its number
    final mayChange = _mayChange(ref, rights);
    final mayJoin = mayChange && !joinings.any((j) => j.goes == who.personId);
    final here = [for (final j in joinings) if (j.stays == who.personId) j];
    final failed = read.hasError && !read.isLoading; // #4414 kept: the shared banner below says it
    if (!mayJoin && here.isEmpty && !failed) return const SizedBox.shrink();
    final name = customer?.displayName ?? names[who.personId] ?? '';
    final help = HelpDot(l10n.helpTopicTwoRecords, anchor: HelpAnchor.membersTwoRecords);
    return FormSection(
      key: const ValueKey('record-joining'),
      title: l10n.recordJoinHeading,
      children: [
        // one symbol for the whole section: beside the first joining, else beside the words that offer one
        for (final joining in here)
          _line(context, ref, joining, names, mayChange: mayChange, help: joining == here.first ? help : null),
        if (failed)
          ReadFailureBanner(
            error: read.error!,
            retryKey: const ValueKey('record-joinings-retry'),
            onRetry: () => ref.invalidate(list),
          ),
        if (mayJoin) ...[
          Row(
            children: [
              Expanded(child: Text(l10n.recordJoinHint, style: Theme.of(context).textTheme.bodySmall)),
              if (here.isEmpty) help,
            ],
          ),
          const FormGap.small(),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton.icon(
              key: const ValueKey('record-join-open'),
              onPressed: name.isEmpty ? null : () => unawaited(_join(context, ref, name)),
              icon: const Icon(Icons.merge),
              label: Text(l10n.recordJoinOpen),
            ),
          ),
        ],
      ],
    );
  }

  /// The record that went into this one: which, when and by whom, and the way back for who may change it. [help] is the
  /// symbol that leads to the guide, null where it stands elsewhere.
  Widget _line(
    BuildContext context,
    WidgetRef ref,
    RecordJoining joining,
    Map<String, String> names, {
    required bool mayChange,
    Widget? help,
  }) {
    final l10n = context.l10n;
    final went = recordTag(l10n, names[joining.goes] ?? '', joining.number);
    final day = personalFormatOf(context).dates(DateShape.date).format(joining.at);
    final by = names[joining.by];
    return Column(
      key: ValueKey('record-joined-${joining.id}'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.merge),
          title: Text(l10n.recordJoinedLine(went)),
          subtitle: Text(by == null ? l10n.recordJoinedOn(day) : l10n.recordJoinedOnBy(day, by)),
          trailing: help,
        ),
        if (mayChange)
          TextButton(
            key: ValueKey('record-separate-${joining.id}'),
            onPressed: () => unawaited(_separate(context, ref, joining, went)),
            child: Text(l10n.recordSeparate),
          ),
        const FormGap.small(),
      ],
    );
  }
}
