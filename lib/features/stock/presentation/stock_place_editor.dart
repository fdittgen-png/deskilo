// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4169 (B1) -- the places of the business: a list of what is kept (the
// system's own places shown, not editable) and one editor for a place: its
// kind, code, name, barcode, the place it is inside and whether it is in use.
// A save names the revision it read; a refusal says why under the place.
import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/ids/request_id.dart';
import '../../../core/l10n/context_l10n.dart';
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

/// A kind of place in the reader's words.
String stockPlaceKindLabel(AppLocalizations l10n, String kind) => switch (StockPlaceKind.of(kind)) {
  StockPlaceKind.site => l10n.stockPlaceKindSite,
  StockPlaceKind.warehouse => l10n.stockPlaceKindWarehouse,
  StockPlaceKind.zone => l10n.stockPlaceKindZone,
  StockPlaceKind.aisle => l10n.stockPlaceKindAisle,
  StockPlaceKind.bay => l10n.stockPlaceKindBay,
  StockPlaceKind.shelf => l10n.stockPlaceKindShelf,
  StockPlaceKind.bin => l10n.stockPlaceKindBin,
  StockPlaceKind.unknown => kind,
};

/// A place by its own code, then its name when it has one (the address is `stockAddress`).
String stockPlaceCodeTitle(StockPlaceConfig p) => p.name.isEmpty ? p.code : '${p.code} · ${p.name}';

/// What a place below a site is used for: picking or reserve.
String stockPlaceRoleLabel(AppLocalizations l10n, String role) =>
    StockPlaceRole.of(role) == StockPlaceRole.reserve ? l10n.stockPlaceRoleReserve : l10n.stockPlaceRolePicking;

/// The editor of one place ([place] null: a new one); true when saved.
Future<bool> showStockPlaceEditor(
  BuildContext context,
  StockConfigCommands commands, {
  required String workspaceId,
  required StockPlaceConfig? place,
  required List<StockPlaceConfig> all,
}) {
  final l10n = context.l10n;
  final draft = _PlaceDraft(place, all);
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
  _PlaceDraft(this.place, List<StockPlaceConfig> all)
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
      all = [
        for (final p in all)
          if (!p.virtual && p.id != place?.id) p,
      ];

  final StockPlaceConfig? place;
  final FormControllers fields;
  final List<StockPlaceConfig> all;

  /// One per editor: a retry of the same save answers once.
  final String requestId = newRequestId();
  String kind;
  String? parent;
  bool active;
  bool receives;
  String? role;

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
      DropdownButtonFormField<String>(
        key: const ValueKey('stock-place-kind'),
        initialValue: kind,
        isExpanded: true,
        decoration: InputDecoration(labelText: l10n.stockPlaceKind),
        items: [
          for (final k in {if (!stockPlaceKinds.contains(kind)) kind, ...stockPlaceKinds})
            DropdownMenuItem(value: k, child: Text(stockPlaceKindLabel(l10n, k))),
        ],
        onChanged: (v) {
          kind = v ?? kind;
          // the parent must be of the level above the new kind
          if (parent != null && !parents.any((p) => p.id == parent)) parent = null;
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
        controller: fields['name'],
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
      DropdownButtonFormField<String?>(
        key: const ValueKey('stock-place-parent'),
        initialValue: parent,
        isExpanded: true,
        decoration: InputDecoration(labelText: l10n.stockPlaceParent),
        items: [
          DropdownMenuItem<String?>(child: Text(l10n.stockPlaceNoParent)),
          for (final p in parents) DropdownMenuItem<String?>(value: p.id, child: Text(stockPlaceCodeTitle(p))),
        ],
        onChanged: (v) {
          parent = v;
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
