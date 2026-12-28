// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the supplier form is opened with and what it is closed with.
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';

import '../../../../core/parties/party_values.dart';
import '../../../../core/people/same_person.dart';
import '../../domain/business_link.dart';

/// What the supplier form was closed with.
sealed class SupplierDialogResult {
  const SupplierDialogResult();
}

/// The supplier was saved under [id].
class SupplierDialogSaved extends SupplierDialogResult {
  const SupplierDialogSaved(this.id);

  final String id;
}

/// A supplier already there (by identifier, or chosen from the caution
/// about a same name): open that one instead.
class SupplierDialogOpenExisting extends SupplierDialogResult {
  const SupplierDialogOpenExisting(this.supplier);

  final Supplier supplier;
}

/// A supplier made from the code of a business, with its link asked.
class SupplierDialogLinked extends SupplierDialogResult {
  const SupplierDialogLinked(this.record);

  final NewLinkedRecord record;
}

/// Somebody who is here in another role was taken: the form goes on for that person, with [start], what was typed.
class SupplierDialogForPerson extends SupplierDialogResult {
  const SupplierDialogForPerson(this.person, this.start);

  final PersonHit person;
  final SupplierStart start;
}

/// What the form of a new supplier opens with when the business knows them already: the party and how to reach them.
typedef SupplierStart = ({PartyValues party, String contact});
