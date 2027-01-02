-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_records_judged()
 RETURNS TABLE(table_name text, condition text, reason text)
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  values ('workspaces', 'id = any ($1)', 'the business itself'),
    ('deployments', 'workspace_id = any ($1) or from_workspace_id = any ($1) or to_workspace_id = any ($1)', 'between its own two rooms'),
    ('organisations', 'head_workspace_id = any ($1)', 'a business in an organisation does not move'),
    ('organisation_houses', 'head_workspace_id = any ($1) or workspace_id = any ($1)', 'a business in an organisation does not move'),
    ('privacy_notices', 'space_id = any ($1)', 'names the business in another column'),
    ('trace_timings', 'space_id = any ($1)', 'names the business in another column'),
    ('workspace_templates', 'owner_workspace_id = any ($1)', 'names the business in another column'),
    ('workspace_template_audiences', 'target_workspace_id = any ($1) or template_id in (select id from public.workspace_templates where owner_workspace_id = any ($1))', 'whom a template is offered to: the offer goes with the template'),
    ('workspace_template_grants', 'template_id in (select id from public.workspace_templates where owner_workspace_id = any ($1))', 'an offer to a person: it goes with the template'),
    ('privacy_notice_acknowledgments', 'notice_id in (select id from public.privacy_notices where space_id = any ($1))', 'a person read a notice of this business: it goes with the notice, the new server has its own'),
    ('push_endpoints', 'member_id in (select id from public.members where workspace_id = any ($1))', 'where a device is told about this business; the same device keeps its other rows'),
    ('badge_auth_attempts', 'workspace_id = any ($1) or kiosk_workspace_id = any ($1)', 'names the business in two columns'),
    ('conversation_participants', 'conversation_id in (select id from public.conversations where workspace_id = any ($1))', 'behind its parent'),
    ('member_employment', 'member_id in (select id from public.members where workspace_id = any ($1))', 'behind its parent'),
    ('member_public_contact', 'member_id in (select id from public.members where workspace_id = any ($1))', 'behind its parent'),
    ('member_preference_overrides', 'member_id in (select id from public.members where workspace_id = any ($1))', 'behind its parent'),
    ('space_inquiry_messages', 'inquiry_id in (select id from public.space_inquiries where workspace_id = any ($1))', 'behind its parent'),
    ('guest_participation_audit', 'participation_id in (select id from public.guest_participations where workspace_id = any ($1))', 'behind its parent'),
    ('message_events', '(message_kind, message_id) in (select * from public.business_messages_of($1))', 'behind its parent'),
    ('message_reactions', '(message_kind, message_id) in (select * from public.business_messages_of($1))', 'behind its parent'),
    ('message_stars', '(message_kind, message_id) in (select * from public.business_messages_of($1))', 'behind its parent'),
    ('interworkspace_orders', 'public.business_shared_left(workspace_id, buyer_workspace_id, $1)', 'the business that stays keeps it, with the name of the other as text'),
    ('interworkspace_changes', 'order_id in (select id from public.interworkspace_orders where public.business_shared_left(workspace_id, buyer_workspace_id, $1))', 'stays with its order'),
    ('interworkspace_deliveries', 'order_id in (select id from public.interworkspace_orders where public.business_shared_left(workspace_id, buyer_workspace_id, $1))', 'stays with its order'),
    ('party_links', 'workspace_id = any ($1)', 'the business whose supplier it names keeps it'),
    ('party_link_decisions', 'link_id in (select id from public.party_links where workspace_id = any ($1))', 'stays with its link'),
    ('billing_party_links', 'workspace_id = any ($1)', 'the business whose customer it names keeps it'),
    ('billing_party_link_decisions', 'link_id in (select id from public.billing_party_links where workspace_id = any ($1))', 'stays with its link'),
    ('invoice_link_deliveries', 'workspace_id = any ($1)', 'goes with its invoice; the business that wrote the invoice keeps it'),
    ('business_old_records', null, 'how far the deletion is'),
    ('business_names_kept', null, 'the name partners read')
  union all
  select t, null, 'belongs to a person, an operator or the server' from unnest(array[
    'account_about', 'account_badge_pins', 'account_blocks', 'account_contact_settings', 'account_conversations',
    'account_field_audience', 'account_group_members', 'account_group_messages', 'account_groups', 'account_messages',
    'account_public_profiles', 'account_whatsapp_shares', 'app_availability_receipts', 'business_departures', 'business_kinds',
    'business_move_codes', 'business_move_passes', 'business_move_tries', 'business_places', 'cash_denominations',
    'counter_country_operations', 'counter_evidence_kinds', 'counter_mandatory_operations', 'currency_reference',
    'database_administrators', 'database_authority_audit', 'deskilo_schema_version', 'directory_people', 'enrolled_installations',
    'event_type_entries', 'exchange_rate_sources', 'export_tables', 'feature_registry_entries', 'federation_inbox_receipts',
    'federation_keys', 'identity_authority', 'identity_bindings', 'identity_federation_clients', 'identity_status_assertions',
    'identity_status_outbox', 'installation_features', 'installation_identity', 'instance_delegates', 'instance_notices',
    'instance_owner_claims', 'label_formats', 'licence_plans', 'look_days', 'look_readings', 'look_scenarios', 'look_visits', 'maintenance_runs', 'maintenance_state', 'mcp_clients',
    'mcp_connection_preparations', 'mcp_connections', 'mcp_disclosure_maximum', 'mcp_eligibility_grants',
    'mcp_eligibility_requests', 'mcp_endpoint_probes', 'mcp_installation_settings', 'mcp_limits', 'mcp_runtime',
    'me_calendar_feeds', 'me_function_preferences', 'me_meeting_guests', 'me_meetings', 'member_column_decisions',
    'membership_fact_outbox', 'membership_fact_state', 'membership_facts', 'membership_snapshot_outbox',
    'membership_snapshot_pages', 'membership_snapshot_watermarks', 'payment_reconciliation_schedule', 'personal_export_tables',
    'personal_invoice_group_items', 'personal_invoice_groups', 'platform_admins', 'presence',
    'profile_birthdays', 'profiles', 'public_directory_sources', 'public_person_cards', 'push_config',
    'session_variants', 'setting_definitions', 'stock_location_kinds', 'stock_reasons', 'stock_units', 'tax_reference',
    'template_field_entries', 'trace_reports', 'workspace_creation_requests']) t
$function$
