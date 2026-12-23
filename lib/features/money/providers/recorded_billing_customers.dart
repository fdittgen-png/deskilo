// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The billing customers as their pages show them while the app is being filmed. The key is the subject's id, as in the
// lists of names and on the documents, so one customer is one invented person everywhere. Nothing made here is saved:
// the form that shows it is read only.
import '../../../core/privacy/recording_privacy.dart';
import '../../profile/domain/personal_info.dart';
import '../domain/billing_customer.dart';
import '../domain/customer_contact.dart';

/// [party] with everything it could be found by replaced; what it is called is what the documents call it. An empty
/// field stays empty; the country, the group and how it is billed stay.
BillingParty recordingBillingParty(BillingParty party) {
  final d = party.draft;
  final id = party.subjectId;
  final shown = recordingIdentity(
    id,
    PersonalInfo(
      firstName: d.firstName,
      lastName: d.lastName,
      street: d.street,
      postalCode: d.postalCode,
      phone: d.phone,
      email: d.email,
      vatId: d.vatId,
      legalId: d.legalId,
    ),
  );
  return BillingParty(
    subjectId: id,
    revision: party.revision,
    status: party.status,
    capacity: party.capacity,
    archived: party.archived,
    paymentMethod: party.paymentMethod,
    oneTime: party.oneTime,
    group: party.group,
    draft: BillingPartyDraft(
      courtesy: d.courtesy,
      firstName: shown.firstName,
      // written as [recordingName] writes it, so that the list and a document say the same name
      lastName: shown.lastName.toUpperCase(),
      company: recordingName(id, d.company),
      street: shown.street,
      postalCode: shown.postalCode,
      city: recordingTown(id, d.city),
      subdivision: d.subdivision,
      countryCode: d.countryCode,
      vatId: shown.vatId,
      legalId: shown.legalId,
      email: shown.email,
      phone: shown.phone,
    ),
  );
}

/// The other address [address] of a customer with its place invented and its recipient under the customer's name. Its
/// label and its note are free text: the label becomes the invented town, the note is left out.
CustomerAddress recordingCustomerAddress(CustomerAddress address) {
  final d = address.draft;
  final shown = recordingIdentity(
    address.id,
    PersonalInfo(street: d.street, postalCode: d.postalCode, phone: d.phone),
  );
  return CustomerAddress(
    id: address.id,
    subjectId: address.subjectId,
    archived: address.archived,
    revision: address.revision,
    draft: CustomerAddressDraft(
      label: recordingTown(address.id, d.label),
      recipient: recordingName(address.subjectId, d.recipient),
      street: shown.street,
      postalCode: shown.postalCode,
      city: recordingTown(address.id, d.city),
      subdivision: d.subdivision,
      countryCode: d.countryCode,
      phone: shown.phone,
      defaultForDelivery: d.defaultForDelivery,
    ),
  );
}

/// The person [contact] known at a customer, invented; what they do there stays, a note about them is left out.
CustomerContact recordingCustomerContact(CustomerContact contact) {
  final shown = recordingIdentity(contact.id, PersonalInfo(email: contact.email, phone: contact.phone));
  return CustomerContact(
    id: contact.id,
    subjectId: contact.subjectId,
    name: recordingName(contact.id, contact.name),
    function: contact.function,
    email: shown.email,
    phone: shown.phone,
    preferred: contact.preferred,
    retired: contact.retired,
    revision: contact.revision,
  );
}

/// The account [account] that reads a customer's invoices, as the address of the invented person of [subjectId].
String recordingAccessAccount(String subjectId, String account) =>
    recordingIdentity(subjectId, PersonalInfo(email: account)).email;
