// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The fields of a project that are rarely needed, folded away under the others: its service category, who leads it, what
// it may cost, and how it is taxed. Each is there only where it has something to choose.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show VatRate;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/dropdown_field.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/kit/field_pair.dart';
import '../../money/presentation/standalone/line_rate_field.dart' show usualRateText, vatRateText;
import '../../money/presentation/widgets/building_place_fields.dart';
import '../../money/presentation/widgets/service_category_picker.dart';
import '../../money/providers/credit_providers.dart' show businessChargesVatProvider;
import '../../money/providers/money_providers.dart' show vatRatesProvider;
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/domain/workspace_permission.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../domain/project.dart';
import 'project_editor_state.dart';
import 'project_form_fields.dart';
import 'project_people_fields.dart';

/// The fold of the project [editor] files, there while it has a field. It is open from the start when one of its fields
/// holds something, and opens when one of them has a problem.
class ProjectMoreFields extends ConsumerStatefulWidget {
  const ProjectMoreFields({super.key, required this.editor, required this.onChosen});

  final ProjectEditorState editor;

  /// Told after a choice is kept, to draw the form again.
  final VoidCallback onChosen;

  @override
  ConsumerState<ProjectMoreFields> createState() => _ProjectMoreFieldsState();
}

/// Holds whether the fold is open.
class _ProjectMoreFieldsState extends ConsumerState<ProjectMoreFields> {
  /// The fields that may stand in the fold.
  static const _folded = {
    ProjectField.category,
    ProjectField.lead,
    ProjectField.costBudget,
    ProjectField.supply,
    ProjectField.placeCountry,
    ProjectField.vatRate,
  };

  final _fold = ExpansibleController();

  /// Whether the fold is drawn: only then its controller answers.
  bool _drawn = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final problems = FormErrorsScope.maybeOf(context)?.errors ?? const <String, String>{};
    if (!problems.keys.any(_folded.contains)) return;
    // a problem nobody sees cannot be repaired; the fold may only move once this frame is drawn
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _drawn) _fold.expand();
    });
  }

  @override
  void dispose() {
    _fold.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fields = _fields();
    _drawn = fields.isNotEmpty;
    if (!_drawn) return const SizedBox.shrink();
    return ExpansionTile(
      key: const ValueKey('project-more'),
      controller: _fold,
      title: Text(context.l10n.projectsMore),
      initiallyExpanded: widget.editor.holdsMore,
      tilePadding: EdgeInsets.zero,
      // the first field's label stands on its border and would be cut at the fold's edge
      childrenPadding: const EdgeInsets.only(top: AppSpacing.sm),
      children: [
        for (final (i, field) in fields.indexed) ...[if (i > 0) const FormGap(), field],
      ],
    );
  }

  /// The fields there are for this person, this business and this server.
  List<Widget> _fields() {
    final editor = widget.editor;
    final permissions = ref.watch(myPermissionsProvider);
    final taxed = editor.keepsFacts && (ref.watch(businessChargesVatProvider) || _heldApart);
    return [
      if (ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.serviceCategories)) _category(),
      ..._paired(
        editor.keepsFacts && projectLeadOffered(ref, editor)
            ? ProjectLeadField(key: const ValueKey('project-field-lead'), editor: editor, onChosen: widget.onChosen)
            : null,
        editor.keepsFacts && permissions.contains(WorkspacePermission.managePurchases)
            ? projectNumberField(editor, ProjectField.costBudget, context.l10n.projectsFieldCostBudget)
            : null,
      ),
      // each on a line of its own: half a line cuts the longer kind of service
      if (taxed) ...[
        _SupplyField(key: const ValueKey('project-field-supply'), editor: editor, onChosen: widget.onChosen),
        if (editor.asksPlace) _place(),
        _RateField(key: const ValueKey('project-field-vat-rate'), editor: editor, onChosen: widget.onChosen),
      ],
    ];
  }

  /// Whether the project is taxed apart, as it was opened or as it is chosen now: the fields then stay while the form is open.
  bool get _heldApart {
    final held = widget.editor.held;
    return widget.editor.taxedApart ||
        held != null && (held.supply != ProjectSupply.general || held.vatRateId != null);
  }

  /// [first] and [second] on one line where both are there, else the one there is.
  List<Widget> _paired(Widget? first, Widget? second) => [
    if (first != null && second != null) FieldPair(first: first, second: second) else ?(first ?? second),
  ];

  /// Where the building stands, and who owes the VAT there.
  Widget _place() => BuildingPlaceFields(
    key: const ValueKey('project-field-place-country'),
    keyPrefix: 'project-place',
    fieldKey: ProjectField.placeCountry,
    home: ref.watch(currentWorkspaceProvider).settled?.countryCode ?? '',
    country: widget.editor.placeCountry,
    customerOwes: widget.editor.placeVatReviewed,
    onChanged: (country, {required owes}) {
      widget.editor
        ..placeCountry = country
        ..placeVatReviewed = owes;
      widget.onChosen();
    },
  );

  /// The project's service category.
  Widget _category() {
    final l10n = context.l10n;
    final editor = widget.editor;
    return ServiceCategoryPicker(
      key: const ValueKey('project-field-category'),
      fieldKey: ProjectField.category,
      workspaceId: editor.request.workspaceId,
      value: editor.category?.id,
      held: editor.held?.categoryId,
      // a name from before stands in the field until a category is chosen; it is no choice of its own
      noneLabel: editor.unlinked ?? l10n.servicesCategoryNone,
      helper: editor.unlinked == null ? null : l10n.projectsChooseCategory,
      onChanged: (c) {
        if (c == null && editor.unlinked != null) return;
        editor
          ..category = c == null ? null : (id: c.id, label: c.label)
          ..unlinked = null;
        widget.onChosen();
      },
    );
  }
}

/// What a project supplies, with the one sentence that says what the choice is for.
class _SupplyField extends StatelessWidget {
  const _SupplyField({super.key, required this.editor, required this.onChosen});

  final ProjectEditorState editor;

  /// Told after the choice is kept, to draw the form again.
  final VoidCallback onChosen;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AppDropdownField<ProjectSupply>(
      fieldKey: ProjectField.supply,
      label: l10n.projectsFieldSupply,
      helper: l10n.projectsSupplyWhy,
      value: editor.supply,
      items: [
        (ProjectSupply.general, l10n.projectsSupplyGeneral),
        (ProjectSupply.property, l10n.projectsSupplyProperty),
      ],
      // recorder-key-exempt: the field is keyed where it is built
      onChanged: (supply) {
        // who owes the VAT abroad was said for the kind of service before
        if (supply != editor.supply) editor.placeVatReviewed = false;
        editor.supply = supply ?? ProjectSupply.general;
        onChosen();
      },
    );
  }
}

/// The VAT rate the drafts of a project carry: the usual one, or another of the business. One switched off since stays
/// shown on the project that holds it.
class _RateField extends ConsumerWidget {
  const _RateField({super.key, required this.editor, required this.onChosen});

  final ProjectEditorState editor;

  /// Told after the choice is kept, to draw the form again.
  final VoidCallback onChosen;

  @override
  Widget build(BuildContext context, WidgetRef ref) => switch (ref.watch(vatRatesProvider)) {
    AsyncValue(:final value?) => _choice(context, value),
    AsyncValue(:final error?) => ReadFailureBanner(error: error, onRetry: () => ref.invalidate(vatRatesProvider)),
    _ => const SizedBox.shrink(),
  };

  /// The choice among [rates].
  Widget _choice(BuildContext context, List<VatRate> rates) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final held = {editor.vatRateId, editor.held?.vatRateId};
    return AppDropdownField<String?>(
      fieldKey: ProjectField.vatRate,
      label: l10n.standaloneInvoiceLineRate,
      value: editor.vatRateId,
      items: [
        (null, usualRateText(l10n, format, rates)),
        for (final r in rates)
          if (r.active || held.contains(r.id)) (r.id, vatRateText(format, r)),
      ],
      // recorder-key-exempt: the field is keyed where it is built
      onChanged: (id) {
        editor.vatRateId = id;
        onChosen();
      },
    );
  }
}
