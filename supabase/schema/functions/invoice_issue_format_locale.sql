-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_issue_format_locale(p_workspace_id uuid, p_member_id uuid, p_parties jsonb, p_at timestamp with time zone)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_country text;
  v_subdivision text;
  v_day date;
begin
  -- what invoice_legal_language_freeze reads (0753), over the legal snapshot invoice_legal_freeze writes before it
  select upper(coalesce(nullif(public.invoice_legal_snapshot(p_workspace_id, p_member_id, p_parties) ->> 'seller_country', ''),
                        w.country_code)),
         coalesce(nullif(p_parties #>> '{seller,subdivision}', ''), w.invoice_legal ->> 'subdivision', ''),
         (coalesce(p_at, now()) at time zone w.timezone)::date
    into v_country, v_subdivision, v_day
    from public.workspaces w where w.id = p_workspace_id;
  return public.invoice_document_language(p_workspace_id, p_member_id, v_country, v_subdivision, v_day)
    || '_' || v_country;
end;
$function$
