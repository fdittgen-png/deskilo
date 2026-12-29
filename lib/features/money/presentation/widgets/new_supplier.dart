// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A new supplier made from the field that picks one.
import 'dart:async';

import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart' show Supplier;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/list_detail_route.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/parties/party_values.dart';
import '../../../../core/ui/app_snack.dart';
import '../../domain/billing_customer.dart';
import '../../domain/business_link.dart' show NewLinkedRecordKind;
import '../../domain/supplier_party_link.dart';
import '../../providers/supplier_providers.dart';
import '../invoice_actions.dart' show workspaceTaxReference;
import '../screens/money_view_data.dart';
import 'new_from_code.dart';
import 'supplier_dialogs.dart';
import 'supplier_save_step.dart' show SuppliersCompared, supplierOwnLabel;

/// What the form of a supplier compares a new one with, the true suppliers of [workspaceId] also while filming, and how
/// its messages name one of them: as the pages show it.
/// The form is for the person [personId], when it is for somebody known.
Future<SuppliersCompared> suppliersToCompare(WidgetRef ref, String workspaceId, {String? personId}) async {
  final shownRead = ref.read(suppliersProvider(workspaceId).future)
    ..ignore(); // awaited below; a read that failed is told once, by the line that waits first
  final sent = await ref.read(suppliersAsSentProvider(workspaceId).future);
  final labels = {for (final s in await shownRead) s.id: supplierOwnLabel(s)};
  // one the pages do not show yet is named by its number alone
  return (
    existing: sent,
    labelOf: (Supplier s) => labels[s.id] ?? s.number,
    asksIn: (workspaceId: workspaceId, personId: personId),
  );
}

/// Makes a new supplier of [workspaceId], from the field that picks one and from the search.
class NewSupplierFlow {
  const NewSupplierFlow(this._ref, {required this.workspaceId});

  final WidgetRef _ref;
  final String workspaceId;

  /// Opens the form and gives the id of the supplier that was made, or of the one already there that the form met; null
  /// when the form was left.
  Future<String?> add(BuildContext context) async => (await _ask(context, null))?.id;

  /// Opens the form filled in with [start], what a business said of itself; gives the id as [add] does.
  Future<String?> addFilled(BuildContext context, SupplierStart start) async => (await _ask(context, start))?.id;

  /// Opens the form with what was typed for [taken], somebody who is here in another role, and links the supplier it made to
  /// them; gives its id, or null when the form was left.
  Future<String?> goOn(BuildContext context, SupplierDialogForPerson taken) async =>
      (await _askFor(context, taken.start, personId: taken.person.id, name: taken.person.name))?.id;

  /// Opens the form filled in with [start] and gives the id of the supplier, and whether it was made now or was here
  /// already; null when the form was left. [personId] is the person it is opened for, if any.
  Future<({String id, bool made})?> _ask(BuildContext context, SupplierStart? start, {String? personId}) async {
    final reference = workspaceTaxReference(_ref);
    if (reference == null) {
      AppSnack.error(context, context.l10n.workspaceTaxContextNotReady);
      return null;
    }
    final command = _ref.read(supplierCommandProvider);
    final compared = await suppliersToCompare(_ref, workspaceId, personId: personId);
    if (!context.mounted) return null;
    final lookupOn = MoneyViewData.gates(_ref).supplierLookupOn;
    final byCode = NewByCode(_ref, workspaceId: workspaceId, kind: NewLinkedRecordKind.supplier);
    final result = await showSupplierDialogFor(
      context,
      start,
      reference: reference,
      business: (country: MoneyViewData.homeCountry(_ref), lookupWorkspaceId: lookupOn ? workspaceId : null, byCode: byCode.ask),
      compared: compared,
      onSave: (draft) => command.save(workspaceId, draft),
    );
    if (!context.mounted) return null;
    switch (result) {
      case null:
        return null;
      case SupplierDialogOpenExisting(:final supplier):
        return (id: supplier.id, made: false);
      case SupplierDialogLinked(:final record):
        byCode.tell(context, record);
        // a business that is linked or asked already answers with the supplier that was here
        return (id: await _read(record.recordId), made: !record.replayed);
      case SupplierDialogForPerson(:final person, :final start):
        return _askFor(context, start, personId: person.id, name: person.name);
      case SupplierDialogSaved(:final id):
        return (id: await _read(id), made: true);
    }
  }

  /// Opens the form with [start] for the person [personId], called [name], and links the supplier it made to them.
  Future<({String id, bool made})?> _askFor(
    BuildContext context,
    SupplierStart start, {
    required String personId,
    required String name,
  }) async {
    final asked = await _ask(context, start, personId: personId);
    if (asked != null && asked.made && context.mounted) await _link(context, asked.id, personId: personId, name: name);
    return asked;
  }

  /// Opens the form for the person [personId], called [name], filled in with their billing [details] where the reader has
  /// them, and links the supplier it made to the person. A link that failed is said and can be tried again; the supplier
  /// stays. One that was here already is opened instead.
  Future<void> addForPerson(
    BuildContext context, {
    required String personId,
    required String name,
    BillingPartyDraft? details,
  }) async {
    final d = details;
    final asked = await _askFor(
      context,
      personId: personId,
      name: name,
      (
        party: d == null
            ? PartyValues(name: name, address: PartyValues.startingIn(MoneyViewData.homeCountry(_ref)).address)
            : PartyValues(
                name: name,
                vatId: d.vatId,
                address: (
                  street: d.street,
                  postalCode: d.postalCode,
                  city: d.city,
                  country: d.countryCode,
                  subdivision: d.subdivision,
                ),
              ),
        contact: d == null ? '' : [d.email, d.phone].where((v) => v.trim().isNotEmpty).firstOrNull ?? '',
      ),
    );
    if (asked == null || asked.made || !context.mounted) return;
    // one that was here may be somebody else: its record says who it is, and lets the reader link it there
    openRecordOver(context, '${Routes.moneySuppliers}/${Uri.encodeComponent(asked.id)}');
  }

  /// Links the supplier [id] to the person; when it does not go through, says so with the way to try again.
  Future<void> _link(BuildContext context, String id, {required String personId, required String name}) async {
    final (:linked, :problem) = await _ref.read(supplierCommandProvider).linkNew(id, personId);
    if (!context.mounted) return;
    _ref.invalidate(supplierPartyMembersProvider(workspaceId));
    if (linked) return;
    if (problem == SupplierPartyLinkProblem.changed) return AppSnack.error(context, context.l10n.supplierPartyChanged);
    AppSnack.error(
      context,
      context.l10n.personRoleSupplierNotLinked(name),
      action: SnackBarAction(
        key: const ValueKey('person-role-supplier-link-again'),
        label: context.l10n.billingCustomersRetry,
        onPressed: () {
          if (context.mounted) unawaited(_link(context, id, personId: personId, name: name));
        },
      ),
    );
  }

  /// Reads the suppliers again, now with the one made, and gives its [id].
  Future<String> _read(String id) async {
    final read = _ref.refresh(suppliersProvider(workspaceId).future);
    await read;
    return id;
  }
}

/// A field that picks a supplier of [workspaceId], drawn by [builder] with the way to a new one: null for whoever may not
/// add one.
class WithNewSupplier extends ConsumerWidget {
  const WithNewSupplier({super.key, required this.workspaceId, required this.onMade, required this.builder});

  final String workspaceId;

  /// Told the id to choose: of the supplier that was made, or of the one already there that the form met.
  final ValueChanged<String> onMade;
  final Widget Function(Future<void> Function()? add) builder;

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      builder(MoneyViewData.mayManagePurchases(ref) ? () => _add(context, ref) : null);

  /// Opens the form of a new supplier and hands on the id to choose, unless the form was left.
  Future<void> _add(BuildContext context, WidgetRef ref) async {
    final id = await NewSupplierFlow(ref, workspaceId: workspaceId).add(context);
    if (id != null && context.mounted) onMade(id);
  }
}
