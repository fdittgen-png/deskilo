// SPDX-License-Identifier: AGPL-3.0-or-later
import 'feature_when_off_kind.dart';
import 'workspace_feature.dart';

/// What each switch does when it is off, for the business itself: its settings, documents, reports and what the whole app does.
const Map<WorkspaceFeature, WhenOff> whenOffSpace = {
  WorkspaceFeature.dataTakeOn: Refuses(
    ['take_on_stage_v1'],
    'the pages that bring in customers, suppliers and items from files',
  ),
  WorkspaceFeature.configurationTransfer: ShownNoMore(
    'the file that carries the whole configuration into another business',
  ),
  WorkspaceFeature.navigationStyle: ShownNoMore("the choice between the bar and the menu in a member's settings"),
  WorkspaceFeature.demoMode: ShownNoMore('the way from the sign-in screen into the invented business'),
  WorkspaceFeature.instanceWizard: ShownNoMore('the guided creation of a new server'),
  WorkspaceFeature.privacyRecords: Refuses(
    [
      'privacy_data_store_retire_v1', 'privacy_data_store_save_v1', 'retention_policy_retire_v1',
      'retention_policy_save_v1',
    ],
    'the pages of the retention policies and the data stores',
  ),
  WorkspaceFeature.validationScopes: KeepsApplying(
    'the persons stored in a rule go on being the ones who validate until the rule is saved again; the choice of them '
    'goes',
  ),
  WorkspaceFeature.validationChain: KeepsApplying(
    'a stored order of validations goes on being followed until the rule is saved again; the choice of it goes',
  ),
  WorkspaceFeature.reportDesignExchange: ShownNoMore("the file that carries a report's design out and in"),
  WorkspaceFeature.reportLayouts: ShownNoMore(
    'the printing of each element at its measured place; the design prints in bands',
  ),
  WorkspaceFeature.multiSite: KeepsApplying(
    'the stored sites go on naming the levels, home sites and documents; only the pages that edit them go',
    functions: ['set_level_site', 'set_member_home_site', 'upsert_site'],
  ),
  WorkspaceFeature.environmentPairs: Refuses(
    ['create_workspace_twin'],
    'the card of the test and the live business, and the creation of a twin',
  ),
  WorkspaceFeature.deployments: Refuses(
    ['deploy_entities'],
    'the page that carries the configuration from one side of a pair to the other',
  ),
  WorkspaceFeature.reportTexts: ShownNoMore("the business's own texts by language, in the editor of the reports"),
  WorkspaceFeature.letterStandard: ShownNoMore('the standard letter for a document that has no design'),
  WorkspaceFeature.formHelpHints: ShownNoMore(
    'the tips on the main screens and the small question mark beside a field',
  ),
  WorkspaceFeature.uiAnimations: ShownNoMore('the transitions between two states of a screen'),
  WorkspaceFeature.memberEnvironments: ShownNoMore(
    'the choice on an invitation whether the person also reaches the live business',
  ),
  WorkspaceFeature.workspaceLibrary: Refuses(
    ['grant_workspace_template', 'grant_workspace_template_business', 'grant_workspace_template_organisation', 'save_workspace_as_template', 'set_workspace_template_visibility'],
    'the page that saves this space as a template and starts from what others offer',
  ),
  WorkspaceFeature.publicHolidays: KeepsApplying(
    "the closed days that were taken over stay closed; only the proposal of a year's holidays goes",
    functions: ['generate_closure_days'],
  ),
  WorkspaceFeature.mainActivitiesOrder: ShownNoMore(
    'the choice of the activity that opens the menu; each role has its built-in order again',
  ),
  WorkspaceFeature.pdfExport: Refuses(
    ['bi_export_snapshot_v1'],
    'the monthly bill and the analyses as a PDF',
  ),
  WorkspaceFeature.dataExport: Refuses(
    ['bi_export_snapshot_v1'],
    'the workbook of all data and the analyses as a table',
  ),
  WorkspaceFeature.invoicePdfTemplate: Refuses(
    ['set_invoice_pdf_template', 'set_invoice_pdf_template_v2'],
    "the owner's words before and after the lines of an invoice",
  ),
  WorkspaceFeature.invoiceAddressWindow: ShownNoMore('the place of the recipient where a window envelope shows it'),
  WorkspaceFeature.documents: ShownNoMore('the library of documents and its entry in the menu and in the settings'),
  WorkspaceFeature.regionalFormats: ShownNoMore("the member's own choice of numbers, dates, clock and time zone"),
  WorkspaceFeature.reportDesigner: ShownNoMore("the full-screen editor of a report's design"),
  WorkspaceFeature.organisation: Refuses(
    [
      'add_business_to_organisation', 'create_organisation', 'create_organisation_house_once', 'rename_organisation',
      'set_house_members_welcome', 'set_organisation_head',
    ],
    "the business as head of the customer's other businesses",
  ),
  WorkspaceFeature.businessesSummary: ShownNoMore('the first page that sums up all businesses of a person'),
  WorkspaceFeature.performanceTraces: ShownNoMore('the measured times of the forms that are sent to the installation'),
  WorkspaceFeature.availabilitySearch: ShownNoMore(
    'the question to the published businesses whether they have a free place',
  ),
  WorkspaceFeature.workspaceVocabulary: Refuses(
    ['set_workspace_lexicon_term'],
    "the business's own words in place of the product's, and the page that sets them",
  ),
  WorkspaceFeature.publicListings: ShownNoMore('the card of this business in the public directory'),
  WorkspaceFeature.workspaceBranding: ShownNoMore(
    "the business's colour in the themes and rooms, and the page that sets it",
  ),
  WorkspaceFeature.customRoles: Refuses(
    ['request_workspace_role'],
    'the roles the business defined, with every permission they added',
  ),
  WorkspaceFeature.customFields: Refuses(
    ['save_workspace_field', 'set_member_field_values'],
    "the business's own questions in the form of a member",
  ),
  WorkspaceFeature.decisionSurface: ShownNoMore('the page of what needs a person and its menu entry'),
  WorkspaceFeature.recordingPrivacy: ShownNoMore(
    'the invented names that cover the real ones while the screen is filmed',
  ),
  WorkspaceFeature.memberAccountMenu: ShownNoMore(
    'the entry My account for a member who administers nothing; it reads Settings again',
  ),
  WorkspaceFeature.mcpAccess: Refuses(
    ['save_mcp_policy'],
    'the page that connects an assistant to this business',
  ),
  WorkspaceFeature.holidayImport: Refuses(
    ['import_closure_days_v2'],
    'the import of the holidays of a country or region from an open source',
  ),
  WorkspaceFeature.capacityKpi: Refuses(
    ['kpi_seat_capacity'],
    'the card of how much of the offered seat time was reserved',
  ),
  WorkspaceFeature.taskRecorder: ShownNoMore('the recorder of the steps of a task and its entry in the menu'),
  WorkspaceFeature.configurableSettings: Refuses(
    ['set_setting'],
    'the pages of the values that can be changed in the app',
  ),
  WorkspaceFeature.webMcp: ShownNoMore("the app's functions offered to an assistant in the browser"),
  WorkspaceFeature.biReportDesigner: Refuses(
    ['bi_view_save'],
    'the page that turns a saved analysis into a report',
  ),
  WorkspaceFeature.purchaseAnalytics: Refuses(
    ['save_cost_allocation_rule_v1'],
    'the figures of the purchases and margins on the page of the analyses',
  ),
  WorkspaceFeature.workspaceOverview: Refuses(
    [
      'class_places_ahead_v1', 'kpi_appointments_ahead', 'kpi_class_places', 'kpi_counter_today',
      'kpi_memberships_current', 'kpi_open_payables', 'kpi_open_quotes', 'kpi_open_receivables',
      'kpi_overdue_receivables', 'kpi_passes_ending', 'kpi_pending_actions_current', 'kpi_session_rows_v1',
      'kpi_session_sale_rows_v1', 'kpi_session_sales', 'kpi_sessions', 'kpi_stock_below_minimum', 'passes_ending_v1',
    ],
    'the first page with the figures of the business',
  ),
  WorkspaceFeature.setupGuide: Refuses(
    ['create_sample_data'],
    'the list of the tasks that lead to the opening',
  ),
  WorkspaceFeature.dataReport: ShownNoMore('the data of the business as a readable PDF'),
  WorkspaceFeature.personalShell: ShownNoMore(
    'the five destinations of Me with their side bar; Me has its earlier form',
  ),
  WorkspaceFeature.quickSearch: ShownNoMore('the search for pages, actions and records, by button and by keyboard'),
  WorkspaceFeature.unitsOfMeasure: Refuses(
    ['unit_conversion_delete_v1', 'unit_conversion_save_v1', 'workspace_unit_archive_v1', 'workspace_unit_save_v1'],
    'the creation and change of units; the list can still be read',
  ),
  WorkspaceFeature.systemDate: Refuses(
    ['set_workspace_clock_v1'],
    'No date can be chosen; a date chosen before stays until it is reset.',
  ),
};
