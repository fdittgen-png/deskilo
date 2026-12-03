// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3630 (studio S1) -- Master data › Practitioners: who gives the business's sessions, the lines the public page may show of
// them, and the services each one gives -- among those offered as a session. Whoever manages the services adds one, changes
// it, and retires one (it stays on the sessions it gave, and can be brought back). The public page shows a practitioner only
// once they agreed to it themselves, and the link to a member is written elsewhere (#3855): neither is set here. The weekly
// hours come with the calendar (S2).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/text/collation.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/time/clock.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/adaptive/page_measures.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/kit/page_title.dart';
import '../../money/domain/service_item.dart';
import '../../money/providers/money_providers.dart' show allServicesProvider;
import '../../workspace/providers/workspace_providers.dart' show currentWorkspaceProvider;
import '../domain/session_resources.dart';
import '../providers/session_providers.dart';

class SessionPractitionersScreen extends ConsumerWidget {
  const SessionPractitionersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final workspace = ref.watch(currentWorkspaceProvider).value;
    return Scaffold(
      appBar: AppBar(title: PageTitle(l10n.sessionPractitionersTitle)),
      floatingActionButton: workspace == null
          ? null
          : FloatingActionButton.extended(
              key: const ValueKey('session-practitioner-add'),
              onPressed: () => _openPractitioner(context, ref, workspace.id, null),
              icon: const Icon(Icons.add),
              label: Text(l10n.sessionPractitionerAdd),
            ),
      body: workspace == null
          ? const SizedBox.shrink()
          : SingleChildScrollView(
              padding: AppSpacing.gutterAll,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: kFormColumnWidth),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(l10n.sessionPractitionersSubtitle),
                      const FormGap(),
                      AsyncReadBody<List<SessionPractitioner>>.part(
                        value: ref.watch(sessionPractitionersProvider(workspace.id)),
                        onRetry: () => ref.invalidate(sessionPractitionersProvider(workspace.id)),
                        data: (all) => _Practitioners(workspaceId: workspace.id, all: all),
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}

/// The services a practitioner may give: those offered as a session, by name, and any they already give.
List<ServiceItem> _givable(List<ServiceItem> services, Set<String> held) =>
    [for (final s in services) if ((s.active && s.session.offered) || held.contains(s.id)) s]
      ..sort((a, b) => compareNames(a.name, b.name));

/// The sheet of a practitioner: the name shown, the public lines and the services given; saved as one write.
Future<void> _openPractitioner(BuildContext context, WidgetRef ref, String workspaceId, SessionPractitioner? held) async {
  final l10n = context.l10n;
  final repository = ref.read(sessionResourceRepositoryProvider);
  final fields = FormControllers({'practitionerName': held?.displayName ?? '', 'practitionerLines': held?.publicLines ?? ''});
  final given = {...?held?.serviceIds};
  await showAppFormSheet(
    context,
    AppFormSheet(
      title: held == null ? l10n.sessionPractitionerNew : l10n.sessionPractitionerEdit,
      submitLabel: MaterialLocalizations.of(context).saveButtonLabel,
      submitKey: const ValueKey('session-practitioner-save'),
      onDispose: fields.dispose,
      validate: () => {
        if (fields.text('practitionerName').trim().isEmpty) 'practitionerName': l10n.sessionNameRequired,
      },
      onSubmit: () async {
        final saved = await runGuarded(
          context,
          domain: 'sessions',
          message: 'session practitioner save failed',
          errorText: l10n.sessionSaveFailed,
          action: () => repository.savePractitioner(
            workspaceId,
            PractitionerDraft(
              displayName: fields.text('practitionerName').trim(),
              publicLines: fields.text('practitionerLines').trim(),
              serviceIds: given,
              // the hours are kept as they are until the calendar edits them (S2)
              hours: held?.hours ?? const [],
            ),
            id: held?.id,
          ),
        );
        ref.invalidate(sessionPractitionersProvider(workspaceId));
        return saved ? null : l10n.sessionSaveFailed;
      },
      builder: (context, refresh) => [
        AppTextField(
          key: const ValueKey('session-practitioner-name'),
          controller: fields['practitionerName'],
          fieldKey: 'practitionerName',
          label: l10n.sessionPractitionerName,
          maxLength: SessionResourceLimits.nameMaxLength,
          autofocus: held == null,
        ),
        AppTextField(
          key: const ValueKey('session-practitioner-lines'),
          controller: fields['practitionerLines'],
          fieldKey: 'practitionerLines',
          label: l10n.sessionPractitionerPublicLines,
          helper: l10n.sessionPractitionerPublicLinesHint,
          maxLines: 3,
          maxLength: SessionResourceLimits.publicLinesMaxLength,
        ),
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
              return Wrap(
                spacing: AppSpacing.sm,
                children: [
                  for (final s in givable)
                    FilterChip(
                      key: ValueKey('session-practitioner-service-${s.id}'),
                      label: Text(s.name),
                      selected: given.contains(s.id),
                      onSelected: (on) {
                        on ? given.add(s.id) : given.remove(s.id);
                        refresh();
                      },
                    ),
                ],
              );
            },
          ),
        ),
      ],
    ),
  );
}

class _Practitioners extends ConsumerWidget {
  const _Practitioners({required this.workspaceId, required this.all});

  final String workspaceId;
  final List<SessionPractitioner> all;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final active = [for (final p in all) if (!p.retired) p];
    final retired = [for (final p in all) if (p.retired) p];
    if (all.isEmpty) return Text(l10n.sessionPractitionersEmpty, key: const ValueKey('session-practitioners-none'));
    Future<void> retire(SessionPractitioner p, {required bool retired}) async {
      final repository = ref.read(sessionResourceRepositoryProvider);
      final at = retired ? ref.read(clockProvider).now() : null;
      await runGuarded(
        context,
        domain: 'sessions',
        message: 'session practitioner retire failed',
        errorText: l10n.sessionSaveFailed,
        action: () => repository.setPractitionerRetired(workspaceId, p.id, retiredAt: at),
      );
      ref.invalidate(sessionPractitionersProvider(workspaceId));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final p in active)
          Card(
            key: ValueKey('session-practitioner-${p.id}'),
            child: ListTile(
              key: ValueKey('session-practitioner-open-${p.id}'),
              title: Text(p.displayName),
              subtitle: Text(l10n.sessionPractitionerServiceCount(p.serviceIds.length)),
              onTap: () => _openPractitioner(context, ref, workspaceId, p),
              trailing: IconButton(
                key: ValueKey('session-practitioner-retire-${p.id}'),
                tooltip: l10n.sessionRetire,
                icon: const Icon(Icons.archive_outlined),
                onPressed: () => retire(p, retired: true),
              ),
            ),
          ),
        if (retired.isNotEmpty) ...[
          const FormGap.large(),
          Text(l10n.sessionRetiredSection, style: Theme.of(context).textTheme.titleSmall),
          const FormGap.small(),
          for (final p in retired)
            Card(
              key: ValueKey('session-practitioner-${p.id}'),
              child: ListTile(
                title: Text(p.displayName),
                trailing: TextButton(
                  key: ValueKey('session-practitioner-restore-${p.id}'),
                  onPressed: () => retire(p, retired: false),
                  child: Text(l10n.sessionRestore),
                ),
              ),
            ),
        ],
      ],
    );
  }
}
