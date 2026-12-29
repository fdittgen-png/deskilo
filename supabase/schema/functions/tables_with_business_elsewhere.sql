-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.tables_with_business_elsewhere()
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select array['workspaces', 'privacy_notices', 'workspace_templates', 'organisations', 'organisation_houses', 'deployments',
               'billing_party_links', 'party_links', 'invoice_link_deliveries',
               'interworkspace_orders', 'interworkspace_changes', 'interworkspace_deliveries',
               'conversation_participants', 'member_employment', 'member_public_contact', 'member_preference_overrides',
               'space_inquiry_messages', 'guest_participation_audit', 'message_events', 'message_reactions', 'message_stars']
$function$
