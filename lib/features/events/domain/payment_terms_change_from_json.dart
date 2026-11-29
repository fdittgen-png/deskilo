// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #881, #4522 -- what a payment_terms_change asks for, read from its payload: the clause text it asks for, or a payment-term
// profile (named as it was when asked), or the business's default again.

/// What a payment_terms_change asks for.
typedef PaymentTermsAsked = ({bool inherit, bool profile, String? profileLabel, String? terms});

/// The request in [payload]: `inherit`, `profile_after` (a profile asked for), `profile_after_label`, `after.payment_terms`.
PaymentTermsAsked paymentTermsAskedFromJson(Map<String, Object?> payload) => (
  inherit: payload['inherit'] == true,
  profile: payload.containsKey('profile_after'),
  profileLabel: payload['profile_after_label'] as String?,
  terms: (payload['after'] as Map?)?['payment_terms'] as String?,
);
