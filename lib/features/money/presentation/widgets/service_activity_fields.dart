// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The parts of a category's sheet that make it an activity, while the business gives sessions: its kind, its own words, its
// rooms and teachers, and its booking rules. A part that holds nothing is closed until somebody opens it, so that a
// category which is only a name stays a short form.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/l10n/lexicon.dart';
import '../../../../core/l10n/lexicon_defaults.dart';
import '../../../../core/settings/settings.dart';
import '../../../../core/state/keeps_shown_people.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/text/collation.dart';
import '../../../../core/text/text_limits.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../domain/service_activity.dart';
import '../../domain/service_category.dart';
import '../../providers/service_activity_provider.dart';
import '../../providers/service_category_providers.dart';
import 'service_activity_draft.dart';

/// The keys under which the form says what is wrong with a part.
abstract final class ActivityField {
  static const variant = 'activityVariant';
  static const words = 'activityWords';
  static const rooms = 'activityRooms';
  static const people = 'activityPeople';
  static const rules = 'activityRules';

  /// The key of one booking rule.
  static String rule(ActivityRule rule) => 'activityRule-${rule.key}';
}

/// The parts of the activity; nothing while the sessions are off.
class ServiceActivityFields extends ConsumerWidget {
  const ServiceActivityFields({super.key, required this.workspaceId, required this.categoryId, required this.draft});

  final String workspaceId;

  /// Null for a category not saved yet.
  final String? categoryId;
  final ServiceActivityDraft draft;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final business = ref.watch(serviceActivityBusinessProvider(workspaceId));
    if (business == null) return const SizedBox.shrink();
    final l10n = context.l10n;
    // rooms or people that could not be read come with the next good read of the categories
    ref.listen(serviceCategoriesProvider(workspaceId), (_, read) {
      final now = read.settled?.where((c) => c.id == categoryId).firstOrNull;
      if (now != null) draft.adoptPlaces(now.activity);
    });
    final held = draft.held;
    return ListenableBuilder(
      listenable: draft,
      builder: (context, _) => Column(
        key: const ValueKey('service-activity'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Part(
            key: const ValueKey('service-activity-kind'),
            title: l10n.serviceActivityKind,
            open: held.variant != null,
            fields: const {ActivityField.variant},
            children: [_VariantField(business, draft)],
          ),
          _Part(
            key: const ValueKey('service-activity-words'),
            title: l10n.serviceActivityWords,
            open: held.words[draft.locale]?.isNotEmpty ?? false,
            fields: const {ActivityField.words},
            children: [_WordFields(business, draft)],
          ),
          _Part(
            key: const ValueKey('service-activity-places'),
            title: l10n.serviceActivityPlaces,
            open: held.roomIds?.isNotEmpty != false || held.practitionerIds?.isNotEmpty != false,
            fields: const {ActivityField.rooms, ActivityField.people},
            children: [_PlaceFields(workspaceId: workspaceId, business: business, draft: draft)],
          ),
          _Part(
            key: const ValueKey('service-activity-rules'),
            title: l10n.memberPageGroupBooking,
            open: held.rules.isNotEmpty,
            fields: {ActivityField.rules, for (final rule in ActivityRule.values) ActivityField.rule(rule)},
            children: [_RuleFields(business, draft)],
          ),
        ],
      ),
    );
  }
}

/// One part of the sheet that opens and closes: [open] from the start when it holds something, and opened by the form when
/// one of its [fields] has a problem, which nobody would see in a closed part.
class _Part extends StatefulWidget {
  const _Part({super.key, required this.title, required this.open, required this.fields, required this.children});

  final String title;
  final bool open;
  final Set<String> fields;
  final List<Widget> children;

  @override
  State<_Part> createState() => _PartState();
}

class _PartState extends State<_Part> {
  final _fold = ExpansibleController();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final errors = FormErrorsScope.maybeOf(context)?.errors ?? const <String, String>{};
    if (!errors.keys.any(widget.fields.contains)) return;
    // the tile is being built: it opens once this frame is drawn
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_fold.isExpanded) _fold.expand();
    });
  }

  @override
  void dispose() {
    _fold.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExpansionTile(
    controller: _fold,
    title: Text(widget.title),
    initiallyExpanded: widget.open,
    maintainState: true,
    tilePadding: EdgeInsets.zero,
    shape: const Border(),
    expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
    children: [const FormGap.small(), ...widget.children, const FormGap()],
  );
}

/// The kind of activity: none, or one of the kinds on offer, each under its family. A kind that is held and no longer
/// offered, or not known here, stays in the list so that it is kept.
class _VariantField extends StatelessWidget {
  const _VariantField(this.business, this.draft);

  final ServiceActivityBusiness business;
  final ServiceActivityDraft draft;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final offered = business.kinds(l10n);
    final held = draft.held.variant;
    final families = {for (final v in offered) v.code: v.family};
    return AppDropdownField<String?>(
      key: const ValueKey('service-activity-variant'),
      fieldKey: ActivityField.variant,
      label: l10n.serviceActivityKind,
      help: HelpDot(l10n.serviceActivityKind, anchor: MoneyHelpAnchor.moneyServiceCategoryActivity),
      value: draft.variant,
      items: [
        (null, l10n.serviceActivityKindNone),
        for (final v in offered) (v.code, v.name),
        if (held != null && !families.containsKey(held))
          (held, business.kindName(l10n, held) ?? l10n.serviceActivityKindUnknown),
      ],
      details: (code) => families[code],
      itemKey: (code) => ValueKey('service-activity-variant-${code ?? 'none'}'),
      onChanged: (code) => draft.variant = code,
    );
  }
}

/// The word that stands for [key] while the activity has none of its own: its kind's, then the business's own, then the
/// word of the kind of business, then the product's.
String _standingWord(BuildContext context, ServiceActivityBusiness business, ServiceActivityDraft draft, String key) {
  final l10n = context.l10n;
  return business.kindWord(l10n, draft.variant, key) ?? lexiconText(context, key: key, fallback: lexiconDefault(l10n, key));
}

/// The words of the activity in the language the app is shown in, each with the word that stands now as its hint.
class _WordFields extends StatelessWidget {
  const _WordFields(this.business, this.draft);

  final ServiceActivityBusiness business;
  final ServiceActivityDraft draft;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.serviceActivityWordsHint, style: Theme.of(context).textTheme.bodySmall),
        for (final MapEntry(:key, value: field) in draft.words.entries) ...[
          const FormGap(),
          AppTextField(
            key: ValueKey('service-activity-word-$key'),
            controller: field,
            label: lexiconDefault(l10n, key),
            hint: _standingWord(context, business, draft, key),
            maxLength: TextLimits.lexiconTerm,
            counter: false,
          ),
        ],
        const FieldProblem(fieldKey: ActivityField.words),
      ],
    );
  }
}

/// The rooms and the teachers of the activity, several of the business's or none for all of them.
class _PlaceFields extends ConsumerWidget {
  const _PlaceFields({required this.workspaceId, required this.business, required this.draft});

  final String workspaceId;
  final ServiceActivityBusiness business;
  final ServiceActivityDraft draft;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final keep = ref.watch(keepsShownPeopleProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.biSalesKindOffice, style: Theme.of(context).textTheme.titleSmall),
        const FormGap.small(),
        _Choices(
          workspaceId: workspaceId,
          name: 'room',
          read: ref.watch(serviceActivityRoomsProvider(workspaceId)).settledRead,
          source: serviceActivityRoomsProvider(workspaceId),
          chosen: draft.rooms,
          toggle: draft.toggleRoom,
          none: l10n.serviceActivityAllRooms,
        ),
        const FieldProblem(fieldKey: ActivityField.rooms),
        const FormGap(),
        Text(_standingWord(context, business, draft, 'sessionPractitionersTitle'), style: Theme.of(context).textTheme.titleSmall),
        const FormGap.small(),
        _Choices(
          workspaceId: workspaceId,
          name: 'person',
          read: ref.watch(serviceActivityPeopleProvider(workspaceId)).shownRead(keep: keep),
          source: serviceActivityPeopleProvider(workspaceId),
          chosen: draft.people,
          toggle: draft.togglePerson,
          none: l10n.serviceActivityEverybody,
        ),
        const FieldProblem(fieldKey: ActivityField.people),
      ],
    );
  }
}

/// One list to choose from. What the category holds could not be read: it says so and offers nothing, since a choice made
/// there would replace what nobody saw.
class _Choices extends ConsumerWidget {
  const _Choices({
    required this.workspaceId,
    required this.name,
    required this.read,
    required this.source,
    required this.chosen,
    required this.toggle,
    required this.none,
  });

  final String workspaceId;

  /// What the keys of the list call one of its choices.
  final String name;
  final AsyncValue<List<ActivityOption>> read;

  /// Where [read] comes from, asked anew by Try again.
  final FutureProvider<List<ActivityOption>> source;

  /// What the activity names; null when that could not be read.
  final Set<String>? chosen;
  final ValueChanged<String> toggle;

  /// The words for no choice.
  final String none;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final chosen = this.chosen;
    if (chosen == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(context.l10n.serviceActivityNotRead, key: ValueKey('service-activity-$name-not-read')),
          TextButton(
            key: ValueKey('service-activity-$name-read-again'),
            onPressed: () => ref.invalidate(serviceCategoriesProvider(workspaceId)),
            child: Text(context.l10n.commonRetry),
          ),
        ],
      );
    }
    return AsyncReadBody<List<ActivityOption>>.part(
      value: read,
      onRetry: () => ref.invalidate(source),
      data: (all) => _chips(context, chosen, all),
    );
  }

  /// The choices of [all] that are offered or [chosen], by name.
  Widget _chips(BuildContext context, Set<String> chosen, List<ActivityOption> all) {
    final offered = [
      for (final o in all)
        if (!o.retired || chosen.contains(o.id)) o,
    ]..sort((a, b) => compareNames(a.name, b.name));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (offered.isNotEmpty)
          AppFilterChips<String>(
            key: ValueKey('service-activity-${name}s'),
            choices: [
              for (final o in offered) AppChoice(value: o.id, label: o.name, key: ValueKey('service-activity-$name-${o.id}')),
            ],
            selected: chosen,
            onToggled: toggle,
          ),
        if (chosen.isEmpty) Text(none, key: ValueKey('service-activity-$name-all'), style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}

/// The booking rules of the activity: the names, the choices and the bounds of the business's settings, each empty for the
/// rule of the business, which stands beside it.
class _RuleFields extends StatelessWidget {
  const _RuleFields(this.business, this.draft);

  final ServiceActivityBusiness business;
  final ServiceActivityDraft draft;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AsyncReadBody<SettingsSet>.part(
      value: business.settings.settledRead,
      onRetry: business.readSettingsAgain,
      data: (settings) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.serviceActivityRulesHint, style: Theme.of(context).textTheme.bodySmall),
          for (final rule in ActivityRule.values)
            if (settings.definitions[rule.setting] case final definition?) ...[
              const FormGap(),
              _field(context, rule, definition, settings.effective[rule.setting]),
            ],
          const FieldProblem(fieldKey: ActivityField.rules),
        ],
      ),
    );
  }

  /// The field of [rule]: a number is typed, a yes or no and a choice are picked.
  Widget _field(BuildContext context, ActivityRule rule, SettingDefinition definition, Object? standing) {
    final l10n = context.l10n;
    final asBusiness = l10n.serviceActivityRuleBusiness(business.settingValue(context, definition, standing));
    if (draft.numbers[rule] case final field?) {
      return AppTextField(
        key: ValueKey('service-activity-rule-${rule.key}'),
        controller: field,
        fieldKey: ActivityField.rule(rule),
        label: business.settingName(l10n, rule.setting),
        helper: asBusiness,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      );
    }
    final choices = definition.type == SettingType.boolean ? const <Object>[true, false] : definition.choices;
    return AppDropdownField<Object?>(
      key: ValueKey('service-activity-rule-${rule.key}'),
      fieldKey: ActivityField.rule(rule),
      label: business.settingName(l10n, rule.setting),
      value: draft.choice(rule),
      items: [(null, asBusiness), for (final c in choices) (c, business.settingValue(context, definition, c))],
      itemKey: (c) => ValueKey('service-activity-rule-${rule.key}-${c ?? 'business'}'),
      onChanged: (c) => draft.choose(rule, c),
    );
  }
}
