// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How the goods of a quote or an order change hands, where they go and by which delivery term: keys of the document's header store. The
// server takes the addresses, copies of what the customer's record says when they are chosen; an app only chooses which.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart';

import 'customer_address.dart';
import 'delivery_term.dart';
import 'goods_sender.dart';

/// How the goods of a document change hands.
enum DeliveryMode {
  /// They stay where they are; the customer takes them over as they stand.
  asIs('as_is'),

  /// Handed over at the counter.
  counter('counter'),

  /// The customer collects them.
  pickup('pickup'),

  /// Brought to an address.
  delivered('delivered'),

  /// A word this app does not know: [DocumentHandover.modeWord] says it.
  unknown('');

  const DeliveryMode(this.wire);

  /// The server's word.
  final String wire;

  /// The mode the server calls [word]; [unknown] for a word this app does not know.
  static DeliveryMode of(String word) => values.firstWhere((m) => m != unknown && m.wire == word, orElse: () => unknown);
}

/// An address of a document: the one chosen, with what was copied from it once the server took it.
@immutable
class HandoverAddress {
  const HandoverAddress({this.addressId, this.draft = const CustomerAddressDraft(), this.countryAssumed = false});

  /// Reads an address of the header, a choice or a copy; a missing text reads as empty.
  factory HandoverAddress.fromJson(Object? raw) {
    final r = JsonReader.of(raw, context: 'handover address');
    return HandoverAddress(
      addressId: r.stringOrNull('address_id'),
      countryAssumed: r.isTrue('country_assumed'),
      draft: CustomerAddressDraft(
        label: r.stringOr('label'),
        recipient: r.stringOr('recipient'),
        street: r.stringOr('street'),
        postalCode: r.stringOr('postal_code'),
        city: r.stringOr('city'),
        subdivision: r.stringOr('subdivision'),
        countryCode: r.stringOr('country_code'),
        phone: r.stringOr('phone'),
        note: r.stringOr('note'),
      ),
    );
  }

  /// The saved address of the customer it is; null: the customer's own.
  final String? addressId;

  /// What the address said when it was taken; empty while it is only chosen.
  final CustomerAddressDraft draft;

  /// Whether the address said no country when it was taken, so the server wrote the business's own.
  final bool countryAssumed;

  /// The address a line of a document says itself, as [raw] holds it; null when it says none.
  static HandoverAddress? ofLine(Object? raw) => raw is Map ? HandoverAddress.fromJson(raw) : null;

  /// The address as a save sends it: the choice, and beside a taken one its street, by which the server sees a copy sent
  /// back that chooses nothing.
  Map<String, Object?> toWire() => {
    'source': addressId == null ? 'customer' : 'saved',
    'address_id': ?addressId,
    if (taken) 'street': draft.street,
  };

  /// All the address says to whoever brings the goods: two with the same words are one place, however they were chosen.
  String get place => [
    draft.recipient,
    draft.street,
    draft.postalCode,
    draft.city,
    draft.subdivision,
    draft.countryCode,
    draft.phone,
    draft.note,
  ].join('\n');

  /// Whether the server took the address, so [draft] holds it.
  bool get taken => [draft.street, draft.postalCode, draft.city].any((part) => part.isNotEmpty);
}

/// The keys of a document's header that say how its goods reach the customer, read and changed together.
@immutable
class DocumentHandover {
  const DocumentHandover([this._values = const {}]);

  /// These keys of [header]; every other key is left out.
  factory DocumentHandover.of(Map<String, Object?> header) => DocumentHandover({
    for (final key in const [modeKey, addressesKey, termKey, wayKey, vatIdKey])
      if (header.containsKey(key)) key: header[key],
  });

  /// The header key of how the goods change hands, as the server names it (also in what it refuses).
  static const modeKey = 'delivery_mode';

  /// The header key of the addresses, as the server names it (also in what it refuses).
  static const addressesKey = 'addresses';

  /// The header key of the delivery term, as the server names it (also in what it refuses).
  static const termKey = 'delivery_term';

  /// The header key of who sends the goods and where goods go that are collected, as the server names it.
  static const wayKey = 'goods_way';

  /// The header key of the customer's VAT number the document is sold with, as the server names it (also in what it refuses).
  static const vatIdKey = 'buyer_vat_id';

  /// The fact the server names when the address chosen is none of the customer's, or none is there.
  static const addressFact = 'delivery_address';

  final Map<String, Object?> _values;

  /// The server's word for how the goods change hands; empty when the document does not say it.
  String get modeWord => switch (_values[modeKey]) { final String word => word, _ => '' };

  /// How the goods change hands; null when the document does not say it.
  DeliveryMode? get mode => modeWord.isEmpty ? null : DeliveryMode.of(modeWord);

  /// The address the goods go to, chosen or taken; null when there is none.
  HandoverAddress? get delivery => switch (_values[addressesKey]) {
    {'delivery': final Map<Object?, Object?> raw} => HandoverAddress.fromJson(raw),
    _ => null,
  };

  /// The delivery term, such as DAP Lyon; null when the document names none.
  DeliveryTerm? get term => DeliveryTerm.of(_values[termKey]);

  /// What [wayKey] holds; empty when the document does not say it.
  Map<String, Object?> get _way => JsonReader.orEmpty(_values[wayKey], context: 'goods way').json;

  /// The [part] of it, '' where it says none.
  String _wayPart(String part) => JsonReader.of(_way, context: 'goods way').stringOr(part);

  /// Who sends the goods, as a person chose it; null when nobody did.
  GoodsSender? get chosenSender => GoodsSender.of(_wayPart('sender'));

  /// Whether the sender a person chose is none of those the delivery term leaves.
  bool get senderAgainstTerm => switch ((chosenSender, DeliveryTermCode.of(term?.code ?? ''))) {
    (final sender?, final code?) => !code.senders.contains(sender),
    _ => false,
  };

  /// Who sends the goods: what a person chose, or the one sender of the delivery term. Null when nobody said it, when the term
  /// leaves two, and when the choice does not fit the term: the twin of the server's goods_way_sender.
  GoodsSender? get sender => senderAgainstTerm ? null : chosenSender ?? term?.sender;

  /// The country goods go to that the customer collects; empty when nobody said it, and they then count as staying.
  String get collectedTo => _wayPart('to');

  /// The document with [sender] sending its goods.
  DocumentHandover withSender(GoodsSender? sender) => DocumentHandover({
    ..._values,
    wayKey: {..._way, 'sender': sender?.wire},
  });

  /// The document with the goods its customer collects going to the country [code]; empty for goods that stay.
  DocumentHandover withCollectedTo(String code) => DocumentHandover({
    ..._values,
    wayKey: {..._way, 'to': code.isEmpty ? null : code},
  });

  /// The customer's VAT number a person chose for the document; null when it follows from where the goods go.
  String? get chosenVatId => switch (_values[vatIdKey]) { final String vatId when vatId.isNotEmpty => vatId, _ => null };

  /// The document sold with the customer's number [vatId]; null takes the stored choice away, which a key left out would not.
  DocumentHandover withVatId(String? vatId) => DocumentHandover({..._values, vatIdKey: vatId});

  /// The document with [term]; null takes the stored one away, which a key left out would not.
  DocumentHandover withTerm(DeliveryTerm? term) => DocumentHandover({..._values, termKey: term?.toWire()});

  /// The document with its goods changing hands as [mode] says. The addresses stay: the server drops them for a mode
  /// that needs none.
  DocumentHandover withMode(DeliveryMode mode) => DocumentHandover({..._values, modeKey: mode.wire});

  /// The document with the saved address [addressId] chosen for its goods, or the customer's own (null). It is a choice
  /// alone: the server copies the address when the document is saved.
  DocumentHandover withAddress(String? addressId) => DocumentHandover({
    ..._values,
    addressesKey: {'delivery': HandoverAddress(addressId: addressId).toWire()},
  });

  /// The keys as a save takes them; a key the document never named is left out, so the server decides it. Addresses
  /// sent back as they were read change nothing.
  Map<String, Object?> toWire() => {..._values};
}
