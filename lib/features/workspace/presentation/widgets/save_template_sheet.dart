// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/kit_metrics.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/give_template_reach.dart';
import '../../application/publish_template.dart';
import '../../domain/configuration_field.dart';
import '../../domain/invitation_message.dart';
import '../../domain/template_preview.dart';
import '../../domain/template_publication.dart';
import '../../domain/workspace_template.dart';
import '../../providers/workspace_providers.dart';
import '../configuration_words.dart';
import 'template_group_label.dart';
import 'template_publish_summary.dart';

/// #1120 — snapshot this space as a template. The key is derived from the
/// name; a second save with the same name updates in place and bumps the
/// version. Everything is stripped SERVER-side.
///
/// #1280 S3 — flow C: before publishing, the owner chooses which groups
/// travel and sees, from the server's allow-list, what never does and which
/// names go with the plan (names are merge keys and cannot be stripped).
Future<void> showSaveTemplateSheet(
    BuildContext context, WidgetRef ref, String workspaceId) async {
  final l10n = context.l10n;
  final saved = await showTask<bool>(
    context,
    size: TaskSize.standard,
    builder: (_) => _SaveTemplateSheet(workspaceId: workspaceId),
  );
  if (saved == true && context.mounted) {
    AppSnack.success(context, l10n.librarySaved);
  }
}

class _SaveTemplateSheet extends ConsumerStatefulWidget {
  const _SaveTemplateSheet({required this.workspaceId});

  final String workspaceId;

  @override
  ConsumerState<_SaveTemplateSheet> createState() => _SaveTemplateSheetState();
}

class _SaveTemplateSheetState extends ConsumerState<_SaveTemplateSheet> {
  late final Future<TemplatePublication> _publication =
      publicationPreview(ref, widget.workspaceId);
  final _name = TextEditingController();
  final _description = TextEditingController();
  final _tags = TextEditingController();

  /// Who may see it, once chosen here; until then what [_before] has.
  TemplateVisibility? _chosenVisibility;
  Set<TemplateGroup>? _groups;
  // #1656 — invitation texts: an explicit choice, off until ticked.
  var _invitationTexts = false;
  var _wordingRefused = false;

  /// The text that names a person, as the last refused save told it.
  ConfigurationTextPlace? _namesAPerson;
  // #1658 — one request per opened sheet: a retry after a lost response
  // is the same publication, never a second version.
  late final String _requestId = newRequestId();

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _tags.dispose();
    super.dispose();
  }

  /// The configurations there are; null while that is not known, and then nothing is saved without a choice of who may
  /// see it: a save over one that others read would end it for them.
  List<WorkspaceTemplate>? get _templates => ref.read(workspaceTemplatesProvider).value;

  /// The own configuration of this name, which the save turns into its next version; null for a new one.
  WorkspaceTemplate? get _before => _named(_name.text.trim(), _templates ?? const []);

  /// The own one among [templates] that a save as [name] replaces.
  WorkspaceTemplate? _named(String name, List<WorkspaceTemplate> templates) {
    final key = templateKeyFrom(name);
    return templates.where((t) => t.ownedBy(widget.workspaceId) && t.key == key).firstOrNull;
  }

  /// Whether it has a name, and it is known who may see it afterwards.
  bool get _mayBeSaved => _name.text.trim().isNotEmpty && (_templates != null || _chosenVisibility != null);

  /// Who may see it after the save: nobody loses it, and nobody gains it, without a choice made here.
  TemplateVisibility get _visibility => _chosenVisibility ?? _before?.visibility ?? TemplateVisibility.private;

  static String neverLabel(AppLocalizations l10n, NeverPublished n) =>
      switch (n.kind) {
        TemplateEntity.sites => l10n.libraryNeverSites,
        TemplateEntity.paymentInstructions => l10n.libraryNeverPayment,
        TemplateEntity.documentDesign => l10n.libraryNeverDocumentDesign,
        TemplateEntity.documentLinks => l10n.libraryNeverDocumentLinks,
        TemplateEntity.invitations => l10n.libraryNeverInvitations,
        TemplateEntity.identity || TemplateEntity.other => n.reason,
      };

  Future<void> _publish(TemplatePublication publication) async {
    final all = publication.groups.toSet();
    final chosen = _groups ?? all;
    // as the form stood when it was saved, whatever is typed while the save runs
    final (name, description, shown) = (_name.text.trim(), _description.text.trim(), _visibility);
    final tags = [
      for (final t in _tags.text.split(','))
        if (t.trim().isNotEmpty) t.trim().toLowerCase(),
    ];
    final withTexts = _invitationTexts && chosen.contains(TemplateGroup.wording);
    setState(() {
      _wordingRefused = false;
      _namesAPerson = null;
    });
    final ok = await runGuarded(
      context,
      domain: 'workspace',
      message: 'save template failed',
      requestId: _requestId,
      action: () async => publishTemplate(
        ref,
        widget.workspaceId,
        name: name,
        description: description,
        visibility: await _visibilityNow(name, shown),
        tags: tags,
        groups: chosen.containsAll(all)
            ? null
            : ([for (final g in chosen) g.wire]..sort()),
        allGroups: [for (final g in all) g.wire],
        invitationTexts: withTexts,
        requestId: _requestId,
      ).catchError((Object e, StackTrace st) {
        // trace-exempt: shown in the sheet; any other failure rethrows.
        final person = namesAPersonRefusal(e);
        final wording = isInvitationTextRefusal(e);
        if (person == null && !wording) Error.throwWithStackTrace(e, st);
        if (mounted) {
          setState(() {
            _wordingRefused = wording;
            _namesAPerson = person;
          });
        }
        Error.throwWithStackTrace(e, st);
      }),
    );
    if (ok && mounted) Navigator.of(context).pop(true);
  }

  /// Who may see [name] as the save writes it: the choice made here, else what the form showed. Read again for that,
  /// because another owner may have closed it meanwhile; it never reaches more people than [shown].
  Future<TemplateVisibility> _visibilityNow(String name, TemplateVisibility shown) async {
    if (_chosenVisibility case final chosen?) return chosen;
    final now = await ref.refresh(workspaceTemplatesProvider.future);
    return narrowerReach(shown, _named(name, now)?.visibility ?? TemplateVisibility.private);
  }

  /// Why the last save was refused, above what is to be changed.
  Widget _refusal(String key, String text) => Text(
        text,
        key: ValueKey(key),
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      );

  /// Which text names a person, after a save that was refused for it; nothing otherwise.
  Widget _personRefusal(AppLocalizations l10n) => switch (_namesAPerson) {
        null => const SizedBox.shrink(),
        final where => Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: _refusal('save-template-names-a-person', configurationNamesAPerson(l10n, where)),
          ),
      };

  /// The name, and beneath it which version the save makes where the name is taken by an own configuration.
  List<Widget> _nameField(AppLocalizations l10n) => [
        AppTextField(
          key: const ValueKey('save-template-name'),
          controller: _name,
          autofocus: true,
          onChanged: (_) => setState(() {}),
          label: l10n.librarySaveName,
        ),
        if (ref.watch(workspaceTemplatesProvider) case AsyncValue(hasValue: false, :final error?))
          ReadFailureBanner(
            key: const ValueKey('save-template-unread'),
            error: error,
            onRetry: () => ref.invalidate(workspaceTemplatesProvider),
          ),
        if (_before case final before?)
          Text(
            l10n.librarySaveNextVersion('${before.templateVersion + 1}'),
            key: const ValueKey('save-template-next-version'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
      ];

  /// Who may see the saved template.
  Widget _visibilityChips(AppLocalizations l10n) => AppChoiceChips<TemplateVisibility>(
        key: const ValueKey('save-template-visibility'),
        choices: [
          for (final v in [
            TemplateVisibility.private,
            TemplateVisibility.shared,
            TemplateVisibility.public,
          ])
            AppChoice(
              value: v,
              key: ValueKey('save-template-${v.name}'),
              label: switch (v) {
                TemplateVisibility.private => l10n.libraryVisibilityPrivate,
                TemplateVisibility.shared => l10n.libraryVisibilityShared,
                _ => l10n.libraryVisibilityPublic,
              },
            ),
        ],
        selected: _visibility,
        onSelected: (v) => setState(() => _chosenVisibility = v),
      );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.md, AppSpacing.md,
          MediaQuery.of(context).viewInsets.bottom + AppSpacing.md),
      child: FutureBuilder<TemplatePublication>(
        future: _publication,
        builder: (context, snap) {
          final publication = snap.data;
          if (publication == null && !snap.hasError) { // #4414 kept: waiting
            return const SizedBox(height: KitMetrics.loadingSlotSheet, child: LoadingView());
          }
          final groups = publication?.groups ?? const <TemplateGroup>[];
          final chosen = _groups ??= groups.toSet();
          final strippedIdentity = publication?.published.any((p) =>
                  p.kind == TemplateEntity.identity &&
                  chosen.contains(p.group) &&
                  p.stripped.isNotEmpty) ??
              false;
          final names = chosen.contains(TemplateGroup.space)
              ? publication?.planNames ?? const <String>[]
              : const <String>[];
          return SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(l10n.librarySave,
                    style: theme.textTheme.titleMedium),
                const SizedBox(height: AppSpacing.md),
                ..._nameField(l10n),
                const SizedBox(height: AppSpacing.sm),
                AppTextField(
                  key: const ValueKey('save-template-description'),
                  controller: _description,
                  maxLines: 2,
                  label: l10n.librarySaveDescription,
                ),
                const SizedBox(height: AppSpacing.sm),
                AppTextField(
                  key: const ValueKey('save-template-tags'),
                  controller: _tags,
                  label: l10n.librarySaveTags,
                ),
                if (publication != null) ...[
                  const SizedBox(height: AppSpacing.md),
                  Text(l10n.libraryPublishGroups,
                      style: theme.textTheme.titleSmall),
                  TemplateProfileLine(chosen: chosen.length, total: groups.length),
                  for (final g in groups)
                    AppCheckbox(
                      key: ValueKey('save-template-group-${g.wire}'),
                      title: templateGroupLabel(l10n, g),
                      value: chosen.contains(g),
                      onChanged: (on) => setState(() =>
                          on ? chosen.add(g) : chosen.remove(g)),
                    ),
                  if (chosen.contains(TemplateGroup.wording)) ...[
                    AppCheckbox(
                      key: const ValueKey('save-template-invitations'),
                      title: l10n.libraryInvitationTexts,
                      value: _invitationTexts,
                      onChanged: (on) => setState(() => _invitationTexts = on),
                    ),
                    Text(
                      l10n.libraryInvitationTextsHint(InvitationTags.workspaceName),
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                  if (_wordingRefused)
                    _refusal('save-template-invitations-refused', l10n.libraryInvitationTextsRefused),
                  if (names.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      l10n.libraryPlanNames(names.join(', ')),
                      key: const ValueKey('save-template-plan-names'),
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                  const SizedBox(height: AppSpacing.md),
                  Text(l10n.libraryNeverPublished,
                      style: theme.textTheme.titleSmall),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    [
                      if (strippedIdentity)
                        l10n.libraryNeverIdentity,
                      for (final n in publication.neverPublished)
                        neverLabel(l10n, n),
                    ].join(' · '),
                    key: const ValueKey('save-template-never'),
                    style: theme.textTheme.bodySmall,
                  ),
                  TemplateLocalNeedsPreview(workspaceId: widget.workspaceId),
                ],
                const SizedBox(height: AppSpacing.md),
                Text(l10n.libraryVisibility,
                    style: theme.textTheme.bodySmall),
                const SizedBox(height: AppSpacing.xs),
                _visibilityChips(l10n),
                if (publication != null && chosen.isEmpty) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    l10n.libraryPublishNothing,
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: theme.colorScheme.error),
                  ),
                ],
                _personRefusal(l10n),
                const SizedBox(height: AppSpacing.md),
                FilledButton.icon(
                  key: const ValueKey('save-template-confirm'),
                  onPressed: publication == null ||
                          chosen.isEmpty ||
                          !_mayBeSaved
                      ? null
                      : () => _publish(publication),
                  icon: const Icon(Icons.check),
                  label:
                      Text(MaterialLocalizations.of(context).saveButtonLabel),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
