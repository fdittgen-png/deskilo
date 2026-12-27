-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.former_member_customer_facts_v1(p_workspace uuid, p_member uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_member public.members;
  v_party public.billing_parties;
begin
  perform public.former_member_customer_guard(p_workspace);
  select * into v_member from public.members m where m.id = p_member and m.workspace_id = p_workspace;
  if v_member.id is null then raise exception 'unknown billing subject' using errcode = 'DKU04'; end if;
  select * into v_party from public.billing_parties b where b.member_id = v_member.id;
  return jsonb_build_object(
    'state', case when v_party.member_id is null then 'none' when v_party.archived_at is null then 'live' else 'archived' end,
    'revision', coalesce(v_party.revision, 0),
    'left_on', case when v_member.status = 'exited' then public.member_left_on(v_member.id) end,
    'possible', not v_member.is_kiosk
                and (v_member.status in ('active', 'paused')
                     or (v_member.status = 'exited' and public.member_left_on(v_member.id) is not null
                         and not public.member_erased(v_member.id))),
    'open_invoice', exists (select 1 from public.invoices i
                             where i.workspace_id = p_workspace and i.member_id = v_member.id and i.voided_at is null
                               and i.credit_of_invoice_id is null and public.invoice_still_due_cents(i.id) > 0),
    'running_order', exists (select 1 from public.customer_orders o
                              where o.workspace_id = p_workspace and o.subject_member_id = v_member.id and o.status = 'confirmed'));
end
$function$
