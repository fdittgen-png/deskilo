-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_practitioner_billing_customer_set_v1(p_workspace_id uuid, p_practitioner_id uuid, p_member_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := public.command_actor(p_workspace_id, 'issueInvoices', 'sessionRoomHire',
                                    'the customer of a practitioner is set by whoever issues invoices',
                                    'hiring out rooms is not switched on');
begin
  if not exists (select 1 from public.session_practitioners p where p.workspace_id = p_workspace_id and p.id = p_practitioner_id) then
    perform public.refuse('DKO17', '{"reason": "practitioner_unknown"}'::jsonb, 'no such practitioner');
  end if;
  if p_member_id is null then
    delete from public.session_practitioner_billing_customers b
     where b.workspace_id = p_workspace_id and b.practitioner_id = p_practitioner_id;
    return;
  end if;
  if not public.session_room_hire_customer_ok(p_workspace_id, p_member_id) then
    perform public.refuse('DKO17', '{"reason": "customer_unknown"}'::jsonb, 'no such customer to invoice');
  end if;
  insert into public.session_practitioner_billing_customers (practitioner_id, workspace_id, member_id, linked_by_member_id)
  values (p_practitioner_id, p_workspace_id, p_member_id, v_me)
  on conflict (practitioner_id) do update set member_id = excluded.member_id, linked_by_member_id = excluded.linked_by_member_id;
end;
$function$
