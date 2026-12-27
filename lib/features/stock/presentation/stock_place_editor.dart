// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4169 (B1) -- the places of the business: a list of what is kept (the
// system's own places shown, not editable) and one editor for a place: its
// kind, code, name, barcode, the place it is inside, where it stands and whether it is in use.
// A save names the revision it read; a refusal says why under the place.
import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/ids/request_id.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/places/plan_places.dart' show PlaceKind, PlaceRef;
import '../../../core/trace/guarded.dart';
import '../../../core/ui/dropdown_field.dart';
import '../../../core/ui/form_kit.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/stock_config.dart';
import '../domain/stock_config_check.dart';
import '../domain/stock_config_commands.dart';
import '../domain/stock_drafts.dart';
import '../domain/stock_vocabularies.dart';
import 'stock_config_text.dart';
import 'stock_place_stands_field.dart';

/// The kind of a place in the reader's language; a kind of a newer server is said in words too, never by its code.
String stockPlaceKindLabel(AppLocalizations l10n, String kind) => switch (StockPlaceKind.of(kind)) {
  StockPlaceKind.site => l10n.stockPlaceKindSite,
  StockPlaceKind.warehouse => l10n.stockPlaceKindWarehouse,
  StockPlaceKind.zone => l10n.stockPlaceKindZone,
  StockPlaceKind.aisle => l10n.stockPlaceKindAisle,
  StockPlaceKind.bay => l10n.stockPlaceKindBay,
  StockPlaceKind.shelf => l10n.stockPlaceKindShelf,
  StockPlaceKind.bin => l10n.stockPlaceKindBin,
  StockPlaceKind.unknown => l10n.stockPlaceKindOther,
};

/// What a place below a site is used for: picking or reserve.
String stockPlaceRoleLabel(AppLocalizations l10n, String role) =>
    StockPlaceRole.of(role) == StockPlaceRole.reserve ? l10n.stockPlaceRoleReserve : l10n.stockPlaceRolePicking;

/// The editor of one place ([place] null: a new one, which opens standing at [stands]); true when saved.
Future<bool> showStockPlaceEditor(
  BuildContext context,
  StockConfigCommands commands, {
  required String workspaceId,
  required StockPlaceConfig? place,
  required List<StockPlaceConfig> all,
  PlaceRef? stands,
}) {
  final l10n = context.l10n;
  final draft = _PlaceDraft(place, all, at: stands);
  return showAppFormSheet(
    context,
    AppFormSheet(
      title: l10n.stockPlaceEditTitle,
      submitLabel: l10n.stockEditSave,
      submitKey: const ValueKey('stock-place-save'),
      onDispose: draft.fields.dispose,
      validate: () => draft.validate(l10n),
      onSubmit: () => draft.save(l10n, commands, workspaceId),
      builder: draft.build,
    ),
  );
}

class _PlaceDraft {
  /// The entries of [place], or of a new one that stands at [at].
  _PlaceDraft(this.place, List<StockPlaceConfig> all, {PlaceRef? at})
    : fields = FormControllers({
        'code': place?.code ?? '',
        'name': place?.name ?? '',
        'barcode': place?.barcode ?? '',
      }),
      kind = place?.kind ?? stockPlaceKinds.first,
      parent = place?.parentId,
      active = place?.active ?? true,
      receives = place?.receivesFromSuppliers ?? true,
      role = place?.pickRole,
      stands = place == null ? at : place.ownStanding?.place,
      standsHidden = place?.ownStanding != null && place?.ownStanding?.place == null,
      all = [
        for (final p in all)
          if (!p.virtual && p.id != place?.id) p,
      ];

  final StockPlaceConfig? place;
  final FormControllers fields;

  /// The name as it is typed, which the place of the plan with the same name is looked up by.
  TextEditingController get nameField => fields['name'];
  final List<StockPlaceConfig> all;

  /// One per editor: a retry of the same save answers once.
  final String requestId = newRequestId();
  String kind;
  String? parent;
  bool active;
  bool receives;
  String? role;

  /// Where the place says that it stands.
  PlaceRef? stands;

  /// Whether it keeps a link to a place that is not open to this member: the save leaves such a link as it is.
  bool standsHidden;

  /// Whether the place is inside no other.
  bool get isRoot => isSite || parent == null;

  /// Where the place it is inside stands.
  StockPlaceStanding? get around => isRoot ? null : all.where((p) => p.id == parent).firstOrNull?.standing;

  /// Takes a whole site off a place that was put into another one: only a place on its own stands at a site.
  void _settleStands() {
    if (!isRoot && stands?.kind == PlaceKind.site.name) stands = null;
  }

  /// What the kind says: a site is a root, a place of a level sits under the level above it.
  List<StockPlaceConfig> get parents => stockParentChoices(kind, all);
  bool get isSite => stockKindLevel(kind) == 1;

  FieldErrors validate(AppLocalizations l10n) => {
    for (final e in checkStockPlace(
      code: fields.text('code'),
      name: fields.text('name'),
      barcode: fields.text('barcode'),
    ).entries)
      e.key: stockRefusalText(l10n, e.value),
  };

  Future<String?> save(AppLocalizations l10n, StockConfigCommands commands, String workspaceId) async {
    return guardSave(
      domain: 'stock',
      message: 'a place was not saved',
      requestId: requestId,
      action: () async {
        await commands.savePlace(
          workspaceId,
          place: StockPlaceDraft(
            kind: kind,
            code: fields.text('code'),
            name: fields.text('name'),
            barcode: fields.text('barcode').isEmpty ? null : fields.text('barcode'),
            parentId: isSite ? null : parent,
            active: active,
            receivesFromSuppliers: !isSite || receives,
            pickRole: isSite ? null : role,
            stands: standsHidden ? null : (place: stands),
          ),
          requestId: requestId,
          placeId: place?.id,
          expectedRevision: place?.revision,
        );
      },
      problem: (e) => stockProblemText(l10n, e),
    );
  }

  List<Widget> build(BuildContext context, VoidCallback refresh) {
    final l10n = context.l10n;
    return [
      AppDropdownField<String>(
        key: const ValueKey('stock-place-kind'),
        label: l10n.stockPlaceKind,
        value: kind,
        items: [
          for (final k in {if (!stockPlaceKinds.contains(kind)) kind, ...stockPlaceKinds})
            (k, stockPlaceKindLabel(l10n, k)),
        ],
        onChanged: (v) {
          kind = v ?? kind;
          // the parent must be of the level above the new kind
          if (parent != null && !parents.any((p) => p.id == parent)) parent = null;
          _settleStands();
          refresh();
        },
      ),
      const FormGap(),
      AppTextField(
        key: const ValueKey('stock-place-code'),
        controller: fields['code'],
        fieldKey: 'code',
        label: l10n.stockPlaceCode,
      ),
      const FormGap(),
      AppTextField(
        key: const ValueKey('stock-place-name'),
        controller: nameField,
        fieldKey: 'name',
        label: l10n.stockPlaceName,
      ),
      const FormGap(),
      AppTextField(
        key: const ValueKey('stock-place-barcode'),
        controller: fields['barcode'],
        fieldKey: 'barcode',
        label: l10n.stockPlaceBarcode,
      ),
      const FormGap(),
      if (!isSite)
      AppDropdownField<String?>(
        key: const ValueKey('stock-place-parent'),
        label: l10n.stockPlaceParent,
        value: parent,
        items: [(null, l10n.stockPlaceNoParent), for (final p in parents) (p.id, stockPlaceCodeTitle(p))],
        onChanged: (v) {
          parent = v;
          _settleStands();
          refresh();
        },
      ),
      StockPlaceStandsField(
        key: const ValueKey('stock-place-stands-field'),
        name: nameField,
        chosen: stands,
        hidden: standsHidden,
        root: isRoot,
        around: around,
        onChanged: (v) {
          stands = v;
          standsHidden = false;
          refresh();
        },
      ),
      if (isSite)
        SwitchListTile(
          key: const ValueKey('stock-place-receives'),
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.stockPlaceReceives),
          subtitle: Text(l10n.stockPlaceReceivesHelp),
          value: receives,
          onChanged: (v) {
            receives = v;
            refresh();
          },
        )
      else
        AppDropdownField<String?>(
          key: const ValueKey('stock-place-role'),
          label: l10n.stockPlaceRole,
          value: role,
          items: [
            (null, l10n.stockPlaceRoleNone),
            ('picking', l10n.stockPlaceRolePicking),
            ('reserve', l10n.stockPlaceRoleReserve),
          ],
          onChanged: (v) {
            role = v;
            refresh();
          },
        ),
      SwitchListTile(
        key: const ValueKey('stock-place-active'),
        contentPadding: EdgeInsets.zero,
        title: Text(l10n.stockPlaceActive),
        value: active,
        onChanged: (v) {
          active = v;
          refresh();
        },
      ),
    ];
  }
}
