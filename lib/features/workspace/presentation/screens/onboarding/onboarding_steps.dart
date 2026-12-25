// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How the place of a new business follows its country. No widget, no provider.

/// A new country: a currency or time zone still at its derived default follows it; an owner's own
/// choice stays. [derived] is what the previous country suggested, [next] what the new one does.
({String currency, String timezone}) placeAfterCountry(
  ({String currency, String timezone}) typed, {
  required ({String currency, String timezone}) derived,
  required ({String currency, String timezone}) next,
}) =>
    (
      currency: typed.currency.trim() == derived.currency ? next.currency : typed.currency,
      timezone: typed.timezone.trim() == derived.timezone ? next.timezone : typed.timezone,
    );
