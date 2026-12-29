// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/calendar/calendar_item.dart';
import '../../../../core/calendar/calendar_kind_labels.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/privacy/recording_privacy.dart';
import '../../../../core/privacy/recording_providers.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/kit/test_mark.dart';
import '../../../workspace/domain/workspace_feature.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../domain/calendar_repository.dart';
import '../../providers/calendar_providers.dart';

/// The business the panel answers for, as its title names it, and whether it is a test.
typedef AccessBusiness = ({String id, String name, bool test});

/// "Who can see this — and who did" (#719).
///
/// GDPR gives a member the right to know who may look at their data
/// and who actually did. Both answers live here, on the screen where
/// the data is: per kind, the RULE in a sentence and the concrete
/// PEOPLE it currently names; then the access log, newest first.
///
/// It answers for [business] and names it, whichever business is open; without one for the open business.
Future<void> showAccessSheet(BuildContext context, WidgetRef ref, {AccessBusiness? business}) =>
    // #4660 -- a task: a side panel at the desk, a sheet on a phone
    showTask<void>(
      context,
      size: TaskSize.standard,
      builder: (_) => _AccessSheet(business),
    );

/// The panel: its title, then the rules and the log once the people in them can be named.
class _AccessSheet extends ConsumerWidget {
  const _AccessSheet(this.business);

  /// Whose rules and log these are; null for the open business.
  final AccessBusiness? business;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final id = business?.id;
    final names = ref.watch(id == null ? memberNamesProvider : memberNamesOfProvider(id));
    final features = id == null
        ? AsyncData(ref.watch(enabledFeaturesSyncProvider))
        : ref.watch(enabledFeaturesOfProvider(id));

    return SafeArea(
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.8,
        child: ListView(
          key: const ValueKey('access-sheet'),
          padding: const EdgeInsets.only(bottom: AppSpacing.lg),
          children: [
            Padding(
              padding: AppSpacing.lgAll,
              child: Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    switch (business) {
                      final of? => l10n.accessWhoCanSeeIn(of.name),
                      null => l10n.calendarWhoCanSee,
                    },
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  if (business?.test ?? false) const TestMark(),
                ],
              ),
            ),
            // a rule without its people would read as if nobody could see anything: the names come first
            AsyncReadBody.part(
              value: names,
              onRetry: () => ref
                ..invalidate(memberNamesProvider)
                ..invalidate(memberNamesOfProvider),
              data: (names) => AsyncReadBody.part(
                value: features,
                onRetry: () => ref
                  ..invalidate(myWorkspacesProvider)
                  ..invalidate(enabledFeaturesOfProvider),
                data: (on) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _Rules(id: id, names: names, negotiations: on.contains(WorkspaceFeature.priceNegotiations)),
                    // the page of the assistants opens for the open business, so that one has to have them as well
                    if (on.contains(WorkspaceFeature.mcpAccess) &&
                        ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.mcpAccess))
                      const _AssistantsLine(),
                    if (on.contains(WorkspaceFeature.dataAccessLog)) _Log(id: id, names: names),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Who may see what: one row for each kind of data, with the people the rule names today.
class _Rules extends ConsumerWidget {
  const _Rules({required this.id, required this.names, required this.negotiations});

  /// The business asked about; null for the open one.
  final String? id;

  /// member id → name in that business.
  final Map<String, String> names;

  /// Whether that business negotiates prices.
  final bool negotiations;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final recording = ref.watch(recordingPrivacyProvider);

    /// [all] in one line; those without a name are counted, so that nobody who may look is left out.
    String listed(Iterable<String> all) {
      final named = all.where((n) => n.isNotEmpty).toList();
      final others = all.length - named.length;
      return [...named, if (others > 0) l10n.decidePeopleUnnamed(others)].join(', ');
    }

    /// The people of [ids] by name.
    String people(List<String> ids) => listed([for (final id in ids) names[id] ?? '']);

    /// The sentence that says who can read it: the people of [ids], or nobody but the reader.
    String who(List<String> ids) => ids.isEmpty ? l10n.accessOnlyYou : l10n.accessBesidesYou(people(ids));

    Widget rule(CalendarKind kind, String text) => ListTile(
          leading: Icon(calendarKindIcon(kind)),
          title: Text(calendarKindLabel(l10n, kind)),
          subtitle: Text(text),
        );

    /// A line for a kind of data the calendar does not have, found again as `access-rule-[key]`.
    Widget line(String key, IconData icon, String title, String text) => ListTile(
          key: ValueKey('access-rule-$key'),
          leading: Icon(icon),
          title: Text(title),
          subtitle: Text(text),
        );

    return AsyncReadBody.part(
      value: ref.watch(whoCanAccessMeProvider(id)),
      onRetry: () => ref.invalidate(whoCanAccessMeProvider(id)),
      data: (access) => Column(children: [
        rule(CalendarKind.reservation, l10n.accessRuleReservations),
        rule(CalendarKind.event, l10n.accessRuleEvents),
        rule(CalendarKind.message, l10n.accessRuleMessages),
        ListTile(
          key: const ValueKey('access-rule-finances'),
          leading: Icon(calendarKindIcon(CalendarKind.invoice)),
          title: Text(calendarKindLabel(l10n, CalendarKind.invoice)),
          subtitle: Text(who(access.finances)),
        ),
        // the server sends these names itself: such a person need not be a member, so the list of members has none
        if (access.billingDocuments case final outside?)
          line(
            'outside',
            Icons.folder_shared_outlined,
            l10n.accessKindOutside,
            l10n.accessRuleOutside(listed(recording ? outside.map((n) => recordingName(n, n)) : outside)),
          ),
        if (access.personal case final ids?)
          line('personal', Icons.badge_outlined, l10n.accessKindPersonal, l10n.accessRulePersonal(who(ids))),
        if (access.pay case final ids?)
          line('pay', Icons.work_outline, l10n.accessKindPay, l10n.accessRulePay(who(ids))),
        if (access.clientRecords case final ids?)
          line(
            'client-records',
            Icons.folder_outlined,
            l10n.accessKindClientRecords,
            l10n.accessRuleClientRecords(who(ids)),
          ),
        // #914 — who administers my profile, while it is
        // still a managed one. Once it is mine the list is
        // empty and the row says so, which is the answer.
        if (access.profile.isNotEmpty)
          line(
            'profile',
            Icons.contact_mail_outlined,
            l10n.accessKindProfile,
            l10n.accessRuleManagedProfile(people(access.profile)),
          ),
        if (negotiations)
          line(
            'negotiations',
            Icons.handshake_outlined,
            l10n.accessKindNegotiations,
            l10n.accessRuleNegotiations(who(access.negotiations)),
          ),
        rule(CalendarKind.reminder, l10n.accessOnlyYou),
      ]),
    );
  }
}

/// The way to the page of the assistants and apps the person connected: what those read is kept there, not here.
class _AssistantsLine extends StatelessWidget {
  const _AssistantsLine();

  @override
  Widget build(BuildContext context) => ListTile(
        key: const ValueKey('access-assistants'),
        leading: const Icon(Icons.smart_toy_outlined),
        title: Text(context.l10n.accessAssistants),
        subtitle: Text(context.l10n.accessAssistantsHint),
        trailing: const Icon(Icons.chevron_right),
        onTap: () {
          final router = GoRouter.of(context);
          Navigator.of(context).pop();
          unawaited(router.push<void>(Routes.assistants));
        },
      );
}

/// Who did look, newest first.
class _Log extends ConsumerWidget {
  const _Log({required this.id, required this.names});

  /// The business asked about; null for the open one.
  final String? id;

  /// member id → name in that business.
  final Map<String, String> names;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final format = ref.watch(appFormatProvider);

    /// Whoever [id] is, by name where there is one.
    String person(String id) => switch (names[id]) {
      final name? when name.isNotEmpty => name,
      _ => l10n.blockedUnnamed,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(),
        Padding(
          padding: AppSpacing.lgAll,
          child: Text(l10n.accessLogTitle, style: theme.textTheme.titleMedium),
        ),
        AsyncReadBody.part(
          value: ref.watch(dataAccessLogProvider(id)),
          onRetry: () => ref.invalidate(dataAccessLogProvider(id)),
          data: (entries) => entries.isEmpty
              ? Padding(
                  padding: AppSpacing.lgH,
                  child: Text(
                    l10n.accessLogEmpty,
                    key: const ValueKey('access-log-empty'),
                    style: theme.textTheme.bodyMedium,
                  ),
                )
              : Column(children: [
                  for (final e in entries.take(100))
                    ListTile(
                      key: ValueKey('access-log-${e.id}'),
                      dense: true,
                      leading: const Icon(Icons.visibility_outlined),
                      title: Text(
                        l10n.accessLogRow(
                          person(e.actorMemberId),
                          switch (e.kind) {
                            DataAccessCategory.negotiations => l10n.accessKindNegotiations,
                            // #914 — a read of a managed profile.
                            DataAccessCategory.profile => l10n.accessKindProfile,
                            DataAccessCategory.unknown => e.category,
                          },
                          person(e.subjectMemberId),
                        ),
                      ),
                      subtitle: Text(format.dateTime(e.at)),
                    ),
                ]),
        ),
      ],
    );
  }
}
