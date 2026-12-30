// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5540 -- which files are Me, wherever they live. A page belongs to Me because a person reads it there, not because of the
// folder its code lies in: finances stay beside the money they show, conversations beside the directory. The guards of Me's
// design language (docs/design/ME_DESIGN_LANGUAGE.md §11) read these lists.

/// Me's own pages.
const String meOwn = 'lib/features/me/presentation/';

/// The Me kit.
const String meKit = 'lib/core/ui/me_kit/';

/// What other features hand to Me: files, or folders that end in a slash. They are drawn from the Me kit alone.
const List<String> meHanded = [
  // conversations, with people and with businesses
  'lib/features/directory/presentation/messenger/',
  'lib/features/directory/presentation/account_messenger_screen.dart',
  'lib/features/directory/presentation/account_messenger_sections.dart',
  'lib/features/directory/presentation/account_thread.dart',
  'lib/features/directory/presentation/reachable_directory.dart',
  // the installations a person is connected to
  'lib/features/directory/presentation/connect_with_identity_sheet.dart',
  'lib/features/directory/presentation/connection_dialog.dart',
  'lib/features/directory/presentation/connections_screen.dart',
  // Discover, and the page of a business there
  'lib/features/directory/presentation/availability_answers.dart',
  'lib/features/directory/presentation/availability_search_screen.dart',
  'lib/features/directory/presentation/directory_carousel.dart',
  'lib/features/directory/presentation/directory_map_pins.dart',
  'lib/features/directory/presentation/directory_row.dart',
  'lib/features/directory/presentation/directory_screen.dart',
  'lib/features/directory/presentation/discovery_facet_filters.dart',
  'lib/features/directory/presentation/discovery_kind_chips.dart',
  'lib/features/directory/presentation/discovery_list_view.dart',
  'lib/features/directory/presentation/discovery_map_view.dart',
  'lib/features/directory/presentation/discovery_narrowing.dart',
  'lib/features/directory/presentation/discovery_nothing.dart',
  'lib/features/directory/presentation/discovery_notices.dart',
  'lib/features/directory/presentation/place_look.dart',
  'lib/features/directory/presentation/public_profile_facts.dart',
  'lib/features/directory/presentation/public_services_section.dart',
  'lib/features/directory/presentation/public_workspace_contacts.dart',
  'lib/features/directory/presentation/public_workspace_view.dart',
  'lib/features/directory/presentation/test_place.dart',
  'lib/features/directory/presentation/space_offers.dart',
  'lib/features/sessions/presentation/class_directory_panel.dart',
  // my finances
  'lib/features/money/presentation/own_finance_export.dart',
  'lib/features/money/presentation/screens/my_finances_screen.dart',
  'lib/features/money/presentation/widgets/billed_section.dart',
  'lib/features/money/presentation/widgets/billing_access_accept_sheet.dart',
  'lib/features/money/presentation/widgets/business_detail_sheet.dart',
  'lib/features/money/presentation/widgets/finance_claim_state.dart',
  'lib/features/money/presentation/widgets/finance_continue_payment.dart',
  'lib/features/money/presentation/widgets/finance_document_views.dart',
  'lib/features/money/presentation/widgets/finance_invoice_peek.dart',
  'lib/features/money/presentation/widgets/finance_selection_bar.dart',
  'lib/features/money/presentation/widgets/finance_selection_confirm.dart',
  'lib/features/money/presentation/widgets/finances_lists.dart',
  'lib/features/money/presentation/widgets/finances_narrowing.dart',
  'lib/features/money/presentation/widgets/finances_owed_summary.dart',
  'lib/features/money/presentation/widgets/invoice_group_header.dart',
  'lib/features/money/presentation/widgets/invoice_group_sheet.dart',
  'lib/features/money/presentation/widgets/invoice_process_sheet.dart',
  'lib/features/money/presentation/widgets/my_businesses_face.dart',
  'lib/features/money/presentation/widgets/my_finances_parts.dart',
  // my reservations, classes and visits
  'lib/features/reservations/presentation/widgets/my_reservation_card.dart',
  'lib/features/reservations/presentation/widgets/my_reservations_body.dart',
  'lib/features/reservations/presentation/widgets/my_reservations_narrowing.dart',
  'lib/features/sessions/presentation/my_session_courses.dart',
  'lib/features/sessions/presentation/my_session_list_row.dart',
  'lib/features/sessions/presentation/my_sessions_list_section.dart',
  'lib/features/sessions/presentation/session_course_entry.dart',
  'lib/features/visits/presentation/my_visit_sheet.dart',
  'lib/features/visits/presentation/my_visits_section.dart',
  // my places as this installation manages them
  'lib/features/profile/presentation/widgets/workspace_owners_sheet.dart',
];

/// What a business shows too: these ask which theme they stand in, and draw themselves in the language of that place.
const List<String> meShared = [
  // the frame that puts Me's theme on
  'lib/app/shell/layer_chrome.dart',
  'lib/core/ui/adaptive/task_surface.dart',
  'lib/core/ui/app_date_picker.dart',
  'lib/core/ui/app_sheet.dart',
  'lib/core/ui/app_snack.dart',
  'lib/core/ui/dropdown_field.dart',
  'lib/core/ui/empty_state.dart',
  'lib/core/ui/inline_banner.dart',
  'lib/core/ui/kit/page_bar.dart',
  'lib/core/ui/kit/sectioned_page.dart',
  'lib/core/ui/row_sign.dart',
  'lib/core/ui/settings_dialog.dart',
  'lib/features/profile/presentation/screens/personal_info_screen.dart',
  'lib/features/profile/presentation/screens/privacy_screen.dart',
  'lib/features/profile/presentation/screens/profiles_screen.dart',
  'lib/features/profile/presentation/screens/settings_screen.dart',
  'lib/features/profile/presentation/widgets/document_language_tile.dart',
  'lib/features/profile/presentation/widgets/pair_card.dart',
  'lib/features/profile/presentation/widgets/regional_formats_section.dart',
  'lib/features/profile/presentation/widgets/settings_section_header.dart',
  'lib/features/workspace/presentation/widgets/instance_owner_tile.dart',
];

/// Whether [path] is one of [entries], or lies in one of its folders.
bool isOf(List<String> entries, String path) =>
    entries.any((entry) => entry.endsWith('/') ? path.startsWith(entry) : path == entry);
