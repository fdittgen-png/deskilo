// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whether the business on the screen sells as an association, by what it stored, its legal form and its kind.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../workspace/domain/known_business_kind.dart';
import '../../../workspace/providers/business_kind_providers.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../domain/seller_kind_preset.dart';

/// The seller kind an invoice of the current business is made with, see [presetSellerKind]. [legalFormCode] is the legal form
/// picked on the page, the stored one where none is given. A build watches what it reads; a save reads it once ([watch]).
String sellerKindHere(WidgetRef ref, {String? legalFormCode, bool watch = true}) {
  final workspace = (watch ? ref.watch(currentWorkspaceProvider) : ref.read(currentWorkspaceProvider)).value;
  final profile = (watch ? ref.watch(businessProfileProvider) : ref.read(businessProfileProvider)).value;
  final legal = InvoiceLegal.fromJson(workspace?.invoiceLegal ?? const {});
  return presetSellerKind(
    stored: legal.sellerKind,
    country: workspace?.countryCode ?? '',
    legalFormCode: legalFormCode ?? legal.legalFormCode,
    associationBusiness: profile?.kind == KnownBusinessKind.association.code,
  );
}
