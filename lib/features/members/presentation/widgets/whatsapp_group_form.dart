// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The form of one WhatsApp group: name, what it is for, invitation link, for whom, in use. It saves what the person saw and what they
// changed, so a value somebody else changed meanwhile is named instead of overwritten.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/failure/moved_value.dart';
import '../../../../core/failure/saved_as_seen.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/moved_value_words.dart';
import '../../../../core/ui/moved_values.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/whatsapp_group_commands.dart';
import '../../domain/whatsapp_group.dart';
import '../../domain/whatsapp_group_draft.dart';
import '../../domain/whatsapp_group_refusal.dart';
import '../../providers/whatsapp_group_providers.dart';
import 'whatsapp_audience_words.dart';
import 'whatsapp_group_actions.dart';

/// Opens the form of [group], or of a new one, and answers what the save said; null when nothing was saved.
Future<WhatsappGroupSaved?> showWhatsappGroupForm(BuildContext context, {required String workspaceId, ManagedWhatsappGroup? group}) async {
  final form = _GroupForm(workspaceId, group);
  final scope = GlobalKey(), l10n = context.l10n;
  await showScopedFormSheet(context, (ref) {
    return AppFormSheet(
      title: group == null ? l10n.whatsappGroupAdd : l10n.whatsappGroupEdit,
      submitLabel: l10n.commonSave,
      submitKey: const ValueKey('whatsapp-group-save'),
      onDispose: form.dispose,
      validate: () => {for (final problem in form.draft.problems(keptLink: group?.link)) problem.field!: whatsappProblemText(l10n, problem)},
      onSubmit: () => form.save(ref, l10n),
      refusedFields: () => switch (form.refused) {
        final problem? when problem.field != null => {problem.field!: whatsappProblemText(l10n, problem)},
        _ => const {},
      },
      builder: (context, refresh) => [
        MovedValuesScope(
          key: scope,
          values: form.moved,
          words: (value) => form.words(context, ref, value),
          child: _Fields(form: form, refresh: refresh),
        ),
      ],
    );
  });
  return form.saved;
}

/// What the form holds while it is open.
class _GroupForm {
  _GroupForm(this.workspaceId, ManagedWhatsappGroup? group)
    : id = group?.id,
      seen = group == null ? null : WhatsappGroupDraft.of(group).toColumns(),
      kind = group?.audience.kind ?? WhatsappAudienceKind.everybody,
      roles = {...?group?.audience.roles},
      thing = group?.audience.id,
      inUse = group?.inUse ?? true,
      fields = FormControllers({
        WhatsappGroupColumn.name: group?.name ?? '',
        WhatsappGroupColumn.purpose: group?.purpose ?? '',
        WhatsappGroupColumn.link: group?.link ?? '',
      });

  final String workspaceId;

  /// Null for a new group.
  final String? id;

  /// By column, what the person was shown; null for a new group.
  final Map<String, Object?>? seen;
  final FormControllers fields;
  WhatsappAudienceKind kind;
  Set<String> roles;

  /// The activity, class, course or site that is chosen.
  String? thing;
  bool inUse;

  /// Why the server refused the last save.
  WhatsappGroupProblem? refused;
  WhatsappGroupSaved? saved;

  /// What the last save said and the id it went under: the same words again are the same request.
  (String, String)? _sent;

  /// Redraws the fields; set by them.
  VoidCallback refresh = () {};

  /// Values somebody else changed since the form showed them. Whoever keeps their own presses Save once more: the button is right there.
  late final moved = MovedValues(put: _put, again: () {});

  /// What the fields hold.
  WhatsappGroupDraft get draft => WhatsappGroupDraft(
    name: fields[WhatsappGroupColumn.name].text,
    purpose: fields[WhatsappGroupColumn.purpose].text,
    link: fields[WhatsappGroupColumn.link].text,
    audience: switch (kind) {
      WhatsappAudienceKind.everybody => WhatsappAudience.everybody,
      WhatsappAudienceKind.roles => roles.isEmpty ? null : WhatsappAudience(kind, roles: roles.toList()..sort()),
      _ => thing == null ? null : WhatsappAudience(kind, id: thing),
    },
    inUse: inUse,
  );

  /// Puts the value stored now into its field.
  void _put(MovedValue value) {
    switch (value.column) {
      case WhatsappGroupColumn.audience:
        final audience = whatsappAudienceOf(value.now);
        kind = audience.kind;
        roles = {...audience.roles};
        thing = audience.id;
      case WhatsappGroupColumn.inUse:
        inUse = value.now == true;
      default:
        fields[value.column].text = '${value.now ?? ''}';
    }
    refresh();
  }

  /// The words for a value that moved: for whom a group is by its names, everything else as it is stored.
  MovedValueWords words(BuildContext context, WidgetRef ref, MovedValue value) {
    final l10n = context.l10n;
    final choices = ref.read(whatsappAudienceChoicesProvider(whatsappChoicesOf(context, workspaceId))).value;
    String? said(Object? stored) => value.column == WhatsappGroupColumn.audience && stored != null
        ? whatsappAudienceLine(l10n, whatsappAudienceOf(stored), choices)
        : null;
    final field = switch (value.column) {
      WhatsappGroupColumn.name => l10n.whatsappGroupName,
      WhatsappGroupColumn.purpose => l10n.whatsappGroupPurpose,
      WhatsappGroupColumn.link => l10n.whatsappGroupLink,
      WhatsappGroupColumn.audience => l10n.whatsappGroupFor,
      _ => l10n.whatsappGroupInUse,
    };
    return itemMovedValueWords(l10n, ref.read(appFormatProvider), value, labels: (field: field, seen: said(value.seen), now: said(value.now)));
  }

  /// Saves what changed; null when it went through or there was nothing to save, else the sentence to show.
  Future<String?> save(WidgetRef ref, AppLocalizations l10n) async {
    refused = null;
    final changes = draft.changesSince(seen == null ? null : {...seen!, ...moved.told});
    if (changes.isEmpty) return null;
    final said = [for (final column in changes.changed.keys) '$column=${whatsappColumnText(column, changes.changed[column])}'].join('\n');
    if (_sent?.$1 != said) _sent = (said, newRequestId());
    try {
      saved = await ref
          .read(whatsappGroupCommandsProvider)
          .save(workspaceId, groupId: id, requestId: _sent!.$2, seen: changes.seen, changes: changes.changed);
      return null;
    } on ValuesChangedMeanwhile catch (e, st) {
      // the columns alone: the values hold the link
      TraceLogger.instance.log(TraceLevel.info, 'members', 'WhatsApp group changed meanwhile', error: e.runtimeType, stackTrace: st);
      moved.refused(e.values);
      return l10n.movedValuesTitle;
    } on WhatsappGroupRefused catch (e, st) {
      TraceLogger.instance.log(TraceLevel.info, 'members', 'WhatsApp group refused', error: e.problem.name, stackTrace: st);
      refused = e.problem;
      return e.problem.field == null ? whatsappProblemText(l10n, e.problem) : '';
    } on Object catch (e, st) {
      // the kind of the failure alone: what was sent holds the link
      TraceLogger.instance.error('members', 'WhatsApp group not saved', error: e.runtimeType, stackTrace: st);
      return l10n.whatsappGroupFailed;
    }
  }

  /// Lets go of the fields.
  void dispose() {
    fields.dispose();
    moved.dispose();
  }
}

/// The fields of the form.
class _Fields extends ConsumerWidget {
  const _Fields({required this.form, required this.refresh});

  final _GroupForm form;
  final VoidCallback refresh;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    form.refresh = refresh;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _text(WhatsappGroupColumn.name, l10n.whatsappGroupName, maxLength: WhatsappGroupDraft.nameLimit),
        const FormGap(),
        _text(WhatsappGroupColumn.purpose, l10n.whatsappGroupPurpose, maxLength: WhatsappGroupDraft.purposeLimit),
        const FormGap(),
        _text(WhatsappGroupColumn.link, l10n.whatsappGroupLink, keyboard: TextInputType.url, helper: l10n.whatsappGroupHowFind),
        const FormGap(),
        MovedValuePlace(columns: const {WhatsappGroupColumn.audience}, child: _ForWhom(form: form, refresh: refresh)),
        const FormGap(),
        MovedValuePlace(
          columns: const {WhatsappGroupColumn.inUse},
          child: AppSwitchRow(
            key: const ValueKey('whatsapp-group-in-use'),
            title: l10n.whatsappGroupInUse,
            subtitle: l10n.whatsappGroupInUseHelp,
            value: form.inUse,
            onChanged: (on) {
              form.inUse = on;
              refresh();
            },
          ),
        ),
      ],
    );
  }

  /// One field with a text, and the note about it when somebody else changed it.
  Widget _text(String column, String label, {int? maxLength, TextInputType? keyboard, String? helper}) => MovedValuePlace(
    columns: {column},
    child: AppTextField(
      key: ValueKey('whatsapp-group-$column'),
      controller: form.fields[column],
      fieldKey: column,
      label: label,
      helper: helper,
      maxLength: maxLength,
      keyboardType: keyboard,
    ),
  );
}

/// For whom the group is: the kind, and what of it the business has.
class _ForWhom extends ConsumerWidget {
  const _ForWhom({required this.form, required this.refresh});

  final _GroupForm form;
  final VoidCallback refresh;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final provider = whatsappAudienceChoicesProvider(whatsappChoicesOf(context, form.workspaceId));
    final read = ref.watch(provider);
    final choices = read.value ?? const {}; // empty-ok: while they are missing the banner below says so and asks again
    final kinds = [
      for (final kind in WhatsappAudienceKind.values)
        if (kind == WhatsappAudienceKind.everybody || kind == WhatsappAudienceKind.roles || kind == form.kind || (choices[kind] ?? const []).isNotEmpty) kind,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppDropdownField<WhatsappAudienceKind>(
          key: const ValueKey('whatsapp-group-for'),
          fieldKey: form.kind == WhatsappAudienceKind.everybody ? WhatsappGroupColumn.audience : null,
          label: l10n.whatsappGroupFor,
          value: form.kind,
          items: [for (final kind in kinds) (kind, whatsappKindWord(l10n, kind))],
          onChanged: (kind) {
            if (kind == null || kind == form.kind) return;
            form
              ..kind = kind
              ..thing = null;
            refresh();
          },
        ),
        if (read case AsyncError(:final error, hasValue: false)) ...[
          const FormGap(),
          ReadFailureBanner(error: error, retryKey: const ValueKey('whatsapp-group-choices-again'), onRetry: () => ref.invalidate(provider)),
        ],
        if (form.kind == WhatsappAudienceKind.roles) ...[
          const FormGap(),
          _roles([...whatsappBaseRoles(l10n), ...?choices[WhatsappAudienceKind.roles]]),
        ] else if (form.kind != WhatsappAudienceKind.everybody && form.kind != WhatsappAudienceKind.unknown) ...[
          const FormGap(),
          AppDropdownField<String>(
            key: const ValueKey('whatsapp-group-which'),
            fieldKey: WhatsappGroupColumn.audience,
            label: l10n.whatsappForWhich,
            value: form.thing,
            items: [
              for (final choice in choices[form.kind] ?? const <WhatsappAudienceChoice>[]) (choice.id, choice.name),
              if (form.thing case final id? when read.hasValue && !(choices[form.kind] ?? const []).any((c) => c.id == id)) (id, l10n.whatsappForGone),
            ],
            onChanged: (id) {
              form.thing = id;
              refresh();
            },
          ),
        ],
      ],
    );
  }

  /// The roles, each with a box to tick, and the problem of none under them.
  Widget _roles(List<WhatsappAudienceChoice> roles) => Builder(
    builder: (context) {
      final problem = FormErrorsScope.maybeOf(context)?.errors[WhatsappGroupColumn.audience];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final role in roles)
            AppCheckbox(
              key: ValueKey('whatsapp-group-role-${role.id}'),
              title: role.name,
              value: form.roles.contains(role.id),
              onChanged: (on) {
                on ? form.roles.add(role.id) : form.roles.remove(role.id);
                refresh();
              },
            ),
          if (problem != null)
            Text(problem, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.error)),
        ],
      );
    },
  );
}
