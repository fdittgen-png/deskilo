-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_dunning_state(p_invoice_id uuid, p_at timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws uuid;
  v_member uuid;
begin
  select workspace_id, member_id into v_ws, v_member from public.invoices where id = p_invoice_id;
  if v_ws is null or auth.uid() is null
     or not (public.has_permission(v_ws, 'issueInvoices')
             or exists (select 1 from public.members m
                         where m.id = v_member and m.user_id = auth.uid())) then
    raise exception 'not allowed to read the dunning state of this invoice';
  end if;
  return public.invoice_dunning_state_core(p_invoice_id, coalesce(p_at, public.business_now(v_ws)));
end $function$
