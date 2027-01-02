// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the app reads is either open to the visitors of the made-up businesses or meant to be closed to them (#5937).
//
// A visitor reads what stands in public.look_readings, and nothing else. A page whose new reading was forgotten there fails for
// them, or goes on with an empty answer, and no test of the page itself sees it. So each function that the app calls and that the
// database declares as only reading has its row in a migration, or its line with a reason in [_closed].
//
// A function that reads and is not declared so is not seen here: 1595_looking_around.sql in the database tests names those.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';

/// The readings a visitor does not get, each with its reason. A reading that shows more than the business chose to show stays here.
const _closed = <String, String>{
  'accounting_connections_v1': 'connection: the accounting software of the business',
  'app_availability_v1': "the operator's page of app versions",
  'badge_pin_needs_review': "key: whether the code of somebody's badge is too short",
  'billing_access_grants_v1': 'invitation: who was let into the bills of a customer; the table is closed to visitors',
  'billing_access_preview_v1': 'invitation: read with the code of one',
  'business_connections_v1': 'connection: everything the business is connected with, read before and after a move',
  'business_mail_sender_v1': 'connection: the address the business sends from, and whether its key is set',
  'business_move_code_v1': 'code: what a person who comes with a moved business types',
  'business_move_people_v1': 'the move of a business to another server: who has come; for its owner alone',
  'business_move_v1': 'the move of a business to another server: where it goes; for its owner alone',
  'business_moved_v1': 'the move of a business to another server; the app does not ask it for a visitor',
  'business_old_records_file_v1': 'the move of a business: the file of every record it leaves behind',
  'business_old_records_v1': 'the move of a business: what it leaves behind, for its owner alone',
  'business_partners_v1': 'the move of a business: which partners on other servers were told',
  'counter_tse_registration_v1': 'connection: the numbers and certificates of the security device of the tills',
  'counter_tse_status_v1': 'connection: the security device of the tills and which of its keys are set',
  'deployable_entities': 'carrying the settings of a test room into the live one: a shown business has no live one',
  'einvoice_receiving_v1': 'connection: the receiving of electronic invoices and its last error',
  'export_my_data': 'the data of an account to take away: a visitor has none',
  'export_my_personal_data_v1': 'the data of an account to take away: a visitor has none',
  'hmrc_connection_v1': 'connection: the tax office of the United Kingdom',
  'inspect_workspace_template': 'templates: shared by businesses that are not shown; the table is closed to visitors',
  'instance_capacity_v1': "the operator's page: how full the server is",
  'instance_jobs_v1': "the operator's page: the work the server does by itself",
  'instance_linked_servers_v1': "the operator's page: the servers this one is linked with",
  'instance_mcp_overview': "the operator's page of the assistant",
  'instance_national_channels_v1': "the operator's page: the channels to the tax offices of all businesses",
  'instance_refused_memberships_v1': "the operator's page: what other servers did not accept from this one",
  'instance_refused_statuses_v1': "the operator's page: what other servers did not accept from this one",
  'instance_responsibles': 'who runs the server; the app does not ask it for a visitor',
  'instance_settled_statuses_v1': "the operator's page: what other servers did not accept and somebody settled",
  'instance_trace_reports_v1': "the operator's page: the error reports of all businesses",
  'instance_trace_timings_v1': "the operator's page: how long the pages of all businesses take",
  'invitation_preview': 'invitation: read with the code of one',
  'kiosk_devices_v1': 'connection: the tablets at the entrance',
  'list_all_workspaces': "the operator's list of every business on the server",
  'list_mcp_eligibility_requests': 'the assistant: who asked for it',
  'look_scenarios_v1': 'read at the door, before a visit; look_answer() lets it through there and nowhere else',
  'mcp_consent_options': 'the assistant: what an account may allow it',
  'mcp_disclosure_status': 'the assistant: what it may be told at most on this server',
  'mcp_endpoint': 'the assistant: the address it connects to',
  'mcp_get_action_confirmation': 'the assistant: an action that waits for the person',
  'mcp_google_status': 'the assistant: the sign-in it uses',
  'mcp_my_action_confirmations': 'the assistant: the actions that wait for the person',
  'mcp_policy_status': 'the assistant: what the server allows it',
  'mcp_usage_summary_mine': 'the assistant: what it did for an account',
  'mcp_usage_summary_workspace': 'the assistant: what it did in a business',
  'me_calendar_feed_v1': 'connection: the calendar an account gives to other programs',
  'my_database_capabilities': 'what an account may do with the server itself and with the assistant',
  'my_identity_status': 'the sign-ins of an account: a visitor has none',
  'my_instance_notices': 'the server itself: what it tells an account',
  'my_mcp_connections': 'the assistant: the connections of an account',
  'my_personal_workspace_refs_v1': 'the places of an account on other servers; the app does not ask it for a visitor',
  'my_rights_requests': 'what an account asked about its own data: a visitor has none',
  'my_workspace_applications': 'the applications of an account to join businesses: a visitor sends none',
  'national_channel_state_v1': 'connection: the channel to the tax office',
  'newer_workspace_templates_v1': 'templates: shared by businesses that are not shown; the table is closed to visitors',
  'operator_business_look_v1': "the operator's page that shows a business to visitors",
  'operator_businesses_at_rest_v1': "the operator's page of the businesses at rest",
  'operator_old_records_v1': "the operator's page of the records of businesses that moved away",
  'operator_shown_businesses_v1': "the operator's page of the shown businesses, with the number of visitors",
  'payment_test_check': 'connection: which kind of keys the payment providers have',
  'preview_deployment': 'carrying the settings of a test room into the live one: a shown business has no live one',
  'preview_my_account': 'how others see an account: a visitor has none',
  'preview_my_erasure': 'what goes when an account is erased: a visitor has none',
  'preview_workspace_template': 'templates: shared by businesses that are not shown; the table is closed to visitors',
  'public_identity_authority': 'how to sign in to this server, asked without an account and without a visit',
  'public_network_descriptor': 'what this server is, asked without an account and without a visit',
  'public_workspace_listing': 'what a business shows on the public page, asked without an account and without a visit',
  'remote_links_v1': 'connection: businesses on other servers; a business with one is not shown',
  'search_available_accounts': 'finds accounts of the whole server, also of businesses that are not shown',
  'search_workspace_templates': 'templates: shared by businesses that are not shown; the table is closed to visitors',
  'stuck_business_days_v1': "the operator's page: the days that did not end, of all businesses",
  'template_local_needs': 'templates: shared by businesses that are not shown; the table is closed to visitors',
  'template_outline': 'templates: shared by businesses that are not shown; the table is closed to visitors',
  'template_publication_preview': 'templates: what the business would share as one; the table is closed to visitors',
  'till_terminal_cashier_boards_v1': 'connection: the boards paired with the tills, with the marks they are known by',
  'till_terminals_v1': 'connection: the boards paired with the tills, with the marks they are known by',
  'vat_tax_point': 'not called: the app names a column and its own files so',
  'visible_account': 'an account of the whole server by its number, also of a business that is not shown',
  'workspace_application_thread': 'the letters between a business and somebody who wants to join',
  'workspace_creation_open_v1': 'whether an account may start a business: a visitor starts none',
  'workspace_template_audiences_v1': 'templates: whom the business shares one with; the table is closed to visitors',
};

/// The functions a signed-in person may call and that only read, by the line the database wrote for each in the [contract].
Set<String> _declaredReadings(String contract) => {
  for (final m in RegExp(
    r'^routine public\.([a-z0-9_]+)\(.*\| function \| \w+ \| (?:stable|immutable) \| exec:\S*\bauthenticated\b',
    multiLine: true,
  ).allMatches(contract))
    m.group(1)!,
};

/// The names of server functions in [source]: every quoted word of their shape. A name that is only mentioned counts too, which asks
/// for a line too many and never for one too few.
Iterable<String> _quotedNames(String source) =>
    RegExp(r'''(['"])([a-z][a-z0-9]*_[a-z0-9_]+)\1''').allMatches(source).map((m) => m.group(2)!);

/// The functions with a row in look_readings, by the statements of the [migrations] that add one.
Set<String> _openToVisitors(Iterable<String> migrations) => {
  for (final sql in migrations)
    for (final statement in RegExp(r'insert into public\.look_readings\b[^;]*;').allMatches(sql))
      for (final row in RegExp(r"\('function', '([a-z0-9_]+)'\)").allMatches(statement.group(0)!)) row.group(1)!,
};

/// What is wrong with the two lists, one sentence for each name.
List<String> _faults({
  required Set<String> called,
  required Set<String> readings,
  required Set<String> open,
  required Map<String, String> closed,
}) => [
  for (final name in called.intersection(readings).difference(open).difference(closed.keys.toSet()).toList()..sort())
    '$name is read by the app and stands in neither list',
  for (final name in closed.keys)
    if (open.contains(name))
      '$name is closed here and open in a migration'
    else if (!called.contains(name) || !readings.contains(name))
      '$name is closed here and the app reads it no more'
    else if (closed[name]!.trim().isEmpty)
      '$name is closed without a reason',
];

void main() {
  test('every reading of the app is open to visitors by a row, or closed to them with a reason', () {
    final called = {for (final f in appAndPackageFiles()) ..._quotedNames(f.readAsStringSync())};
    final readings = _declaredReadings(File('assets/instance/contract.txt').readAsStringSync());
    final open = _openToVisitors(sqlFiles('supabase/migrations').map((f) => f.readAsStringSync()));
    // the three sources are read at all
    expect(called.intersection(readings).length, greaterThan(400));
    expect(open.length, greaterThan(300));
    expect(
      _faults(called: called, readings: readings, open: open, closed: _closed),
      isEmpty,
      reason:
          'add the row to public.look_readings in the migration of the function, with a test that a visitor reads it, as in '
          'supabase/tests/database/1602_what_visitors_may_read.sql; or, if it shows more than a business chose to show, '
          'its line with the reason in _closed',
    );
  });

  test('the rule names a reading that stands in neither list, and a line that says nothing any more', () {
    const contract = '''
routine public.a_v1(p uuid) -> jsonb | function | definer | stable | exec:authenticated,service_role | body:1
routine public.b_v1(p uuid) -> jsonb | function | definer | stable | exec:authenticated,service_role | body:2
routine public.c_v1(p uuid) -> jsonb | function | definer | volatile | exec:authenticated,service_role | body:3
routine public.d_v1(p uuid) -> jsonb | function | definer | stable | exec:service_role | body:4
routine public.e_v1() -> jsonb | function | invoker | immutable | exec:anon,authenticated | body:5
''';
    expect(_quotedNames('client.rpc("a_v1"); const b = \'b_v1\'; say(\'refuse\', \'two words_x\');'), ['a_v1', 'b_v1']);
    final readings = _declaredReadings(contract);
    expect(readings, {'a_v1', 'b_v1', 'e_v1'});
    final open = _openToVisitors([
      "insert into public.look_readings (kind, name) values\n('table', 'b_v1'), ('function', 'a_v1');",
      "insert into public.others (kind, name) values ('function', 'b_v1');",
    ]);
    expect(open, {'a_v1'});
    List<String> faults(Map<String, String> closed) =>
        _faults(called: {'a_v1', 'b_v1', 'c_v1', 'd_v1'}, readings: readings, open: open, closed: closed);
    expect(faults({}), ['b_v1 is read by the app and stands in neither list']);
    expect(faults({'b_v1': 'the assistant'}), isEmpty);
    expect(faults({'b_v1': ' '}), ['b_v1 is closed without a reason']);
    expect(faults({'b_v1': 'the assistant', 'a_v1': 'a key'}), ['a_v1 is closed here and open in a migration']);
    expect(faults({'b_v1': 'the assistant', 'e_v1': 'a key'}), ['e_v1 is closed here and the app reads it no more']);
  });
}
