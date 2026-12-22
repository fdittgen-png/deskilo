// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

/// The seller's tax representative (BG-11): its name (BT-62), its VAT number
/// (BT-63) and the country of its address (BT-69), the three facts the norm
/// makes mandatory.
typedef TaxRepresentative = ({String name, String vatId, String country});

/// The representative a frozen party names; null when it names none.
TaxRepresentative? taxRepresentativeFromSnapshot(JsonReader? party) => party == null
    ? null
    : (
        name: party.stringOr('name'),
        vatId: party.stringOr('vat_id'),
        country: party.stringOr('country'),
      );
