-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.einvoice_inbox_same_content(p_entry einvoice_inbox, p_parsed jsonb)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select (p_entry.document_type in ('381', '396', '261')) = (coalesce(p_parsed ->> 'document_type', '380') in ('381', '396', '261'))
     and p_entry.issue_date = (p_parsed ->> 'issue_date')::date
     and p_entry.currency = p_parsed ->> 'currency'
     and p_entry.net_cents = (p_parsed ->> 'net_cents')::bigint
     and p_entry.tax_cents = (p_parsed ->> 'tax_cents')::bigint
     and p_entry.gross_cents = (p_parsed ->> 'gross_cents')::bigint;
$function$
