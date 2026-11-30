-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.message_ref_workspace(p_kind text, p_id uuid)
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case p_kind
    when 'res' then (select workspace_id from public.reservations where id = p_id)
    when 'seat' then (select workspace_id from public.seats where id = p_id)
    when 'desk' then (select workspace_id from public.desks where id = p_id)
    when 'office' then (select workspace_id from public.offices where id = p_id)
    when 'level' then (select workspace_id from public.levels where id = p_id)
    when 'alert' then (select workspace_id from public.events where id = p_id)
    when 'validation' then (select workspace_id from public.events where id = p_id)
    when 'invoice' then (select workspace_id from public.invoices where id = p_id)
    when 'refund' then (select workspace_id from public.invoices where id = p_id)
    when 'payment' then (select workspace_id from public.ledger_entries where id = p_id)
  end;
$function$
