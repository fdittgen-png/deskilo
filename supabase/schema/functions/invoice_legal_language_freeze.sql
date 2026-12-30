-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_legal_language_freeze()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_country text;
  v_subdivision text;
  v_day date;
begin
  -- The rules in force on the invoice's own day of issue, in its business's
  -- zone: a replay decides what the issue decided. #5113: the country is
  -- invoice_issuer_country's.
  select public.invoice_issuer_country(new.workspace_id, new.legal_snapshot),
         coalesce(nullif(new.parties #>> '{seller,subdivision}', ''), w.invoice_legal ->> 'subdivision', ''),
         (coalesce(new.issued_at, public.business_now(new.workspace_id)) at time zone w.timezone)::date
    into v_country, v_subdivision, v_day
    from public.workspaces w where w.id = new.workspace_id;
  new.document_language := public.invoice_document_language(
    new.workspace_id, new.member_id, v_country, v_subdivision, v_day);
  new.format_locale := new.document_language || '_' || v_country;
  return new;
end;
$function$
