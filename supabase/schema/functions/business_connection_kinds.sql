-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_connection_kinds()
 RETURNS TABLE(place integer, kind text, group_key text, tables text[])
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  values (1, 'payments', 'payments', array['payment_credentials']),
         (2, 'einvoices', 'einvoices', array['einvoice_credentials']),
         (3, 'tse', 'tills', array['counter_tse_connections']),
         (4, 'terminals', 'tills', array['till_terminals', 'till_terminal_codes', 'till_terminal_leases']),
         (5, 'boards', 'tills', array['kiosk_devices']),
         (6, 'badges', 'badges', array['member_badges']),
         (7, 'public_page', 'public_page', array['public_workspace_cards']),
         (8, 'accounting', 'accounting', array['accounting_connections']),
         (9, 'assistants', 'assistants', array['mcp_connection_scopes']),
         (10, 'calendars', 'assistants', array['me_calendar_feeds']),
         (11, 'partners', 'others', array['remote_business_links', 'remote_link_handshakes', 'remote_link_invitations']),
         (12, 'invitations', 'others', array['invitations', 'billing_access_grants', 'billing_party_link_codes'])
$function$
