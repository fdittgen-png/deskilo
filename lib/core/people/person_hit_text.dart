// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What is said of somebody who is here already: the same words under the fields of a form and at the line of a file.
import '../../l10n/app_localizations.dart';
import 'same_person.dart';

/// How sure it is that [hit] is the same, as a heading above who it is; null for a name alone, which is only a quiet line,
/// and for a person beside a company.
String? personHitSureness(AppLocalizations l10n, PersonHit hit) => hit.relation != PersonHitRelation.same
    ? null
    : switch (hit.strength) {
        PersonHitStrength.probably => l10n.alreadyHereProbably,
        PersonHitStrength.couldBe => l10n.alreadyHereCouldBe,
        PersonHitStrength.nameOnly => null,
      };

/// Who [hit] is, in one sentence: "Sophie Martin is here already: customer since March 2026, 3 invoices". [month] writes the
/// month of a day; without it no day is said.
String personHitText(AppLocalizations l10n, PersonHit hit, {String Function(DateTime day)? month}) {
  final since = month == null ? null : hit.since;
  final what = [
    switch (hit.kind) {
      PersonHitKind.customer => since == null ? l10n.alreadyHereCustomer : l10n.alreadyHereCustomerSince(month!(since)),
      PersonHitKind.member => since == null ? l10n.organisationRoleMember : l10n.alreadyHereMemberSince(month!(since)),
      PersonHitKind.client => l10n.alreadyHereClient,
      PersonHitKind.formerMember => switch (month == null ? null : hit.until) {
        final until? => l10n.alreadyHereWasMemberUntil(month!(until)),
        null => l10n.alreadyHereWasMember,
      },
      PersonHitKind.teacher => l10n.alreadyHereTeaches,
      PersonHitKind.supplier => l10n.alreadyHereSupplier,
      PersonHitKind.customerContact || PersonHitKind.supplierContact => l10n.alreadyHereContactAt(hit.of ?? ''),
    },
    if (hit.roles.contains('customer')) l10n.alreadyHereCustomer,
    if (hit.roles.contains('teacher')) l10n.alreadyHereTeaches,
    if (hit.roles.contains('supplier')) l10n.alreadyHereSupplier,
    if (hit.invoices case final count? when count > 0) l10n.invoiceCountShown(count),
    if (hit.archived) l10n.suppliersArchivedTag,
  ].join(', ');
  return switch (hit.relation) {
    PersonHitRelation.same => l10n.alreadyHereIs(hit.name, what),
    PersonHitRelation.worksFor => l10n.alreadyHereWorksFor(hit.name, what),
    PersonHitRelation.contactOf => l10n.alreadyHereContactOf(hit.name, what),
  };
}
