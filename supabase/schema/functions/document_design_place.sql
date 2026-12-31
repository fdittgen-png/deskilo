-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.document_design_place(p_document text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case
    when p_document = 'invoice' then 'root'
    when p_document = 'proforma' then 'proforma'
    when p_document = 'statement' then 'statement'
    when p_document ~ '^r[1-9]$' then 'reminders'
    when p_document ~ '^r[0-9]+$' then null
    when p_document ~ '^[a-z][a-z0-9_]*$' then 'docs'
  end;
$function$
