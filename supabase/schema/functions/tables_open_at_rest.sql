-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.tables_open_at_rest()
 RETURNS TABLE(table_name text, reason text)
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  values ('businesses_at_rest', 'says who is at rest'),
         ('shown_businesses', 'says who is at rest and shown'),
         ('business_late_payments', 'what a provider still says of a business that has left'),
         ('badge_auth_attempts', 'a limit of this server against guessing'),
         ('public_availability_reads', 'a limit of this server for a public page'),
         ('realtime_deletions', 'a short-lived mark for open apps'),
         ('trace_timings', 'a measurement of this server'),
         ('push_endpoints', 'the address of a person''s phone, renewed when the app starts'),
         ('mcp_usage', 'the count and the limits of the assistants on this server'),
         ('mcp_idempotency', 'keeps a repeated call of an assistant from acting twice'),
         ('mcp_action_confirmations', 'short-lived questions of an assistant to its person'),
         ('mcp_connection_scopes', 'what a person allows an assistant, and takes back'),
         ('profiles', 'belongs to a person'),
         ('workspace_creation_requests', 'belongs to the server'),
         ('workspace_template_audiences', 'belongs to the business that made the template')
$function$
