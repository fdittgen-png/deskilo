// SPDX-License-Identifier: AGPL-3.0-or-later

/// The seller's tax representative (BG-11): its name (BT-62), its VAT number
/// (BT-63) and the country of its address (BT-69), the three facts the norm
/// makes mandatory.
typedef TaxRepresentative = ({String name, String vatId, String country});

/// The representative a frozen party names; null when it names none.
TaxRepresentative? taxRepresentativeFromSnapshot(Object? json) => json is! Map
    ? null
    : (
        name: json['name'] as String? ?? '',
        vatId: json['vat_id'] as String? ?? '',
        country: json['country'] as String? ?? '',
      );
