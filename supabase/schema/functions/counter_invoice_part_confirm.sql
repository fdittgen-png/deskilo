-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_invoice_part_confirm(p_event_id uuid, p_member_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_event public.events;
begin
  select * into v_event from public.events e where e.id = p_event_id for update;
  if v_event.status <> 'pending' then return; end if;
  insert into public.event_decisions (event_id, member_id, decision) values (p_event_id, p_member_id, 'accept');
  update public.events set status = 'confirmed', decided_at = public.business_now(v_event.workspace_id) where id = p_event_id;
  update public.invoice_matches set status = 'confirmed' where event_id = p_event_id;
  if coalesce(v_event.payload ->> 'additional', 'false') = 'true' then
    update public.invoice_matches m
       set paid_cents = m.paid_cents + jr.amount_cents, resolution = jr.resolution,
           note = case when jr.note = '' then m.note else jr.note end, payment_ledger_id = jr.payment_ledger_id,
           matched_at = public.business_now(v_event.workspace_id), by_name = jr.by_name
      from public.invoice_match_payments jr
     where jr.event_id = p_event_id and m.invoice_id = jr.invoice_id;
  end if;
end
$function$
