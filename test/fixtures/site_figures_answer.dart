// SPDX-License-Identifier: AGPL-3.0-or-later

/// An answer of `site_figures_v1` as the server writes it: two currencies, a deleted site, every note, no classes.
Map<String, Object?> siteFiguresAnswer() => {
  'from': '2026-06',
  'to': '2026-07',
  'timezone': 'Europe/Paris',
  'currency': 'EUR',
  'taken_over_on': '2026-07-04',
  'not_over': true,
  'computed_at': '2026-07-20T08:00:00+00:00',
  'sites': [
    {'id': 'site-a', 'name': 'Atelier', 'gone': false},
    {'id': 'site-b', 'name': 'Garage', 'gone': false},
    {'id': 'site-old', 'name': 'Quai', 'gone': true},
  ],
  'figures': {
    'bookings': {
      'partly': true,
      'parts': [
        _part('EUR', '120050', '2000', {'site-a': '100000', 'site-old': '18050'}),
        _part('USD', '30000', '0', {'site-b': '30000'}),
      ],
    },
    'rentals': {
      'partly': false,
      'parts': [_part('EUR', '0', '0', {})],
    },
    'costs': {
      'partly': false,
      'parts': [_part('EUR', '-500', '-500', {})],
    },
    'hours': {
      'partly': false,
      'parts': [_part(null, '5400.5', '0', {'site-a': '5400.5'})],
    },
    'goods': {
      'partly': false,
      'parts': [_part('EUR', '7000', '3000', {'site-a': '4000'})],
    },
  },
};

/// One figure in one currency, the amounts as text.
Map<String, Object?> _part(String? currency, String total, String notPlaced, Map<String, String> sites) => {
  'currency': currency,
  'total': total,
  'not_placed': notPlaced,
  'sites': [
    for (final MapEntry(:key, :value) in sites.entries) {'site_id': key, 'amount': value},
  ],
};
