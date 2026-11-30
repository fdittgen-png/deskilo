-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.posting_entry(p_journal text, p_kind text, p_day date, p_document_id uuid, p_number text, p_currency text, p_lines jsonb)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select jsonb_build_array(jsonb_build_object(
    'journal', p_journal, 'kind', p_kind, 'date', p_day, 'document_id', p_document_id,
    'document_number', p_number, 'currency', p_currency, 'lines', p_lines));
$function$
