-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.credit_note_refund_pay(p_invoice_id uuid, p_note text, p_amount_cents integer, p_day date, p_way text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_invoice public.invoices;
  v_actor public.members;
  v_actor_name text;
  v_note text := btrim(coalesce(p_note, ''));
  v_has_policy boolean;
  v_event_id uuid;
  v_refund_id uuid;
  v_amount int;
begin
  select * into v_invoice from public.invoices where id = p_invoice_id;
  -- An unknown document is refused in the words for another business's.
  v_actor := public.issuing_member(v_invoice.workspace_id);
  v_amount := public.credit_note_refund_check(p_invoice_id, p_amount_cents, p_day, p_way);
  select coalesce(display_name, '') into v_actor_name
    from public.profiles where id = v_actor.user_id;

  v_has_policy := exists (
    select 1 from public.validation_policies vp
    where vp.workspace_id = v_invoice.workspace_id
      and vp.event_type = 'invoice_payment');

  insert into public.events
    (workspace_id, type, action, actor_member_id, subject_member_id,
     payload, status, decided_at)
  values
    (v_invoice.workspace_id, 'invoice_payment', 'submitted',
     v_actor.id, v_invoice.member_id,
     jsonb_build_object(
       'invoice_id', v_invoice.id,
       'number', v_invoice.number,
       'due_cents', v_invoice.total_cents,
       'paid_cents', v_amount,
       'amount_cents', v_amount,
       'resolution', 'refunded',
       'note', v_note) || jsonb_strip_nulls(jsonb_build_object('day', p_day, 'way', p_way)),
     case when v_has_policy then 'pending' else 'confirmed' end,
     case when v_has_policy then null else public.business_now(v_invoice.workspace_id) end)
  returning id into v_event_id;

  insert into public.credit_note_refunds
    (workspace_id, invoice_id, member_id, amount_cents, paid_at, way, note, status, event_id, by_name)
  values
    (v_invoice.workspace_id, p_invoice_id, v_invoice.member_id, v_amount,
     coalesce((p_day + time '12:00') at time zone (
       select coalesce(nullif(w.timezone, ''), 'UTC') from public.workspaces w where w.id = v_invoice.workspace_id), public.business_now(v_invoice.workspace_id)),
     p_way, v_note, 'pending', v_event_id, coalesce(v_actor_name, ''))
  returning id into v_refund_id;
  if not v_has_policy then
    perform public.credit_note_refund_apply(v_refund_id);
  elsif p_way is distinct from 'credit'
        and not exists (select 1 from public.invoice_matches where invoice_id = p_invoice_id) then
    -- the first payout waits as a match; a further part, or one kept as credit, waits as its row alone
    insert into public.invoice_matches
      (workspace_id, invoice_id, paid_cents, resolution, note, status, event_id, by_name)
    values
      (v_invoice.workspace_id, p_invoice_id, v_amount, 'refunded', v_note, 'pending', v_event_id, v_actor_name);
  end if;
end;
$function$
