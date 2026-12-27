// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Answers of the server about all projects of a business, for the tests of the figures and of their page.

/// An answer of `kpi_project_hours` over March 2025: 26 h 30 min, 24 h of it billed for, on two projects and by one
/// member, one who is not known by name, and the suppliers.
Map<String, Object?> projectHoursAnswer({bool over = true}) => {
  'kpi': 'projects.hours',
  'version': 1,
  'from': '2025-03',
  'to': '2025-03',
  'minutes': 1590,
  'billable_minutes': 1440,
  'projects': [
    {'project_id': 'p-shop', 'title': 'Shop relaunch', 'minutes': 990, 'billable_minutes': 960},
    {'project_id': 'p-logo', 'title': 'Logo', 'minutes': 600, 'billable_minutes': 480},
  ],
  'people': [
    {'member_id': 'm-ada', 'external': false, 'minutes': 990, 'billable_minutes': 960},
    {'member_id': null, 'external': true, 'minutes': 360, 'billable_minutes': 360},
    {'member_id': 'm-gone', 'external': false, 'minutes': 240, 'billable_minutes': 120},
  ],
  'quality': over ? const <String>[] : const ['partial'],
  'reasons': over ? const <String>[] : const ['period_not_over'],
  'computed_at': '2025-04-02T08:00:00Z',
};

/// An answer of `kpi_project_hours` over a month without work.
Map<String, Object?> noProjectHoursAnswer() => {
  ...projectHoursAnswer(),
  'minutes': 0,
  'billable_minutes': 0,
  'projects': const <Object?>[],
  'people': const <Object?>[],
};

/// An answer of `kpi_project_margin` over March 2025. With [withVat] two costs of the logo say no amount before VAT, so
/// neither the logo nor the whole has a margin; [other] documents are in another currency.
Map<String, Object?> projectMarginAnswer({bool withVat = false, int other = 0}) => {
  'kpi': 'projects.margin',
  'version': 1,
  'from': '2025-03',
  'to': '2025-03',
  'currency': 'EUR',
  'sales_minor': '500000',
  'cost_minor': '120000',
  'margin_minor': withVat ? null : '380000',
  'projects': [
    {
      'project_id': 'p-shop',
      'title': 'Shop relaunch',
      'sales_minor': '400000',
      'cost_minor': '20000',
      'margin_minor': '380000',
      'costs_with_vat': 0,
      'other_currency': other,
    },
    {
      'project_id': 'p-logo',
      'title': 'Logo',
      'sales_minor': '100000',
      'cost_minor': '100000',
      'margin_minor': withVat ? null : '0',
      'costs_with_vat': withVat ? 2 : 0,
      'other_currency': 0,
    },
  ],
  'costs_with_vat': withVat ? 2 : 0,
  'other_currency': other,
  'quality': [if (other > 0) 'partial', if (withVat) 'unavailable'],
  'reasons': [if (withVat) 'costs_with_vat', if (other > 0) 'other_currency'],
  'computed_at': '2025-04-02T08:00:00Z',
};
