-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_deposit_release(p_deposit uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_d public.session_deposits;
  v_actor public.members;
begin
  select * into v_d from public.session_deposits d where d.id = p_deposit for update;
  if v_d.state <> 'held' then
    return;
  end if;
  update public.payment_intents p set claim_withdrawn_at = public.business_now(v_d.workspace_id)
   where p.workspace_id = v_d.workspace_id and v_d.invoice_id = any (p.claimed_invoice_ids) and p.status = 'created'
     and p.claim_withdrawn_at is null;
  select m.* into v_actor from public.invoices i join public.members m on m.id = i.issuer_member_id where i.id = v_d.invoice_id;
  update public.session_deposits
     set state = 'lapsed', lapsed_at = public.business_now(v_d.workspace_id),
         credit_note_id = public.invoice_credit_note_whole_core(v_d.workspace_id, v_d.invoice_id, v_actor,
                            md5('session_deposit_lapse:' || v_d.id::text)::uuid)
   where id = v_d.id;
  perform public.session_deposits_follow_settlement(v_d.invoice_id);
end;
$function$
