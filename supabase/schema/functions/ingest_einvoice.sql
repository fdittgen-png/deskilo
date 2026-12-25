-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.ingest_einvoice(p_workspace_id uuid, p_syntax text, p_xml text, p_parsed jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_taken record;
begin
  if not public.has_permission(p_workspace_id, 'approveExpenses') then
    raise exception 'not allowed to receive supplier invoices' using errcode = 'DKN01';
  end if;
  select * into v_taken from public.einvoice_inbox_take(p_workspace_id, p_syntax, p_xml, p_parsed, false);
  if v_taken.outcome = 'known' then
    raise exception 'this invoice is already in the inbox' using errcode = 'DKI16', detail = 'already_here';
  elsif v_taken.outcome = 'totals_differ' then
    raise exception 'net plus tax is not the gross amount' using errcode = 'DKI16', detail = 'totals_differ';
  end if;
  return v_taken.inbox_id;
end;
$function$
