-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.entity_row_key(p_table text, p_row jsonb)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select case p_table
    when 'vat_rates' then (p_row->>'label') || '@' || (p_row->>'percent')
    when 'fee_bands' then p_row->>'from_pct'
    when 'closure_days' then p_row->>'day'
    when 'validation_policies' then coalesce(p_row->>'event_type', 'default')
    when 'workspace_documents' then (p_row->>'title') || '@' || (p_row->>'url')
    when 'number_sequences' then p_row->>'journal'
    when 'workspace_field_definitions' then p_row->>'key'
    when 'business_settings' then p_row->>'key'
    when 'session_settings' then 'generate_weeks_ahead'
    when 'workspace_setup_journeys' then 'setup_answers'
    when 'workspace_roles' then p_row->>'key'
    else p_row->>'name' end;
$function$
