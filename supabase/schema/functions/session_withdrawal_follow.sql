-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_withdrawal_follow(p_notice uuid, p_by members DEFAULT NULL::members)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_n public.session_withdrawal_notices;
  v_pp public.session_place_purchases;
  v_e public.session_entitlements;
  v_inv public.invoices;
  v_actor public.members;
  v_booking uuid;
  v_deadline timestamptz;
  v_back int := 0;
  v_used int := 0;
  v_total int;
  v_credit jsonb;
begin
  select * into strict v_n from public.session_withdrawal_notices n where n.id = p_notice;
  select * into strict v_pp from public.session_place_purchases d where d.id = v_n.purchase_id;
  begin
    if v_pp.state = 'held' then
      perform public.session_place_purchase_lapse(v_pp.id, true);
      select * into strict v_pp from public.session_place_purchases d where d.id = v_n.purchase_id;
    end if;
    if v_pp.state = 'lapsed' then
      insert into public.session_withdrawal_steps (workspace_id, notice_id, account_id, step, credit_note_id, credit_minor)
      values (v_n.workspace_id, v_n.id, v_n.account_id, 'released', v_pp.credit_note_id,
              case when v_pp.credit_note_id is not null then v_pp.amount_minor end);
      return;
    end if;
    -- the person's own lock, taken by every booking of theirs: none is paid with this pass between here and its end
    perform pg_advisory_xact_lock(hashtextextended('session_member:' || b.member_id::text, 0))
      from public.session_bookings b where b.id = v_pp.booking_id;
    -- the places still to come that this pass pays for, the next one first
    for v_booking, v_deadline in
      select b.id, b.cancel_deadline from public.session_entitlement_uses u join public.session_bookings b on b.id = u.booking_id
        join public.sessions s on s.id = b.session_id
       where u.entitlement_id = v_n.entitlement_id and u.state = 'used' and b.state = 'booked' and s.starts_at > public.business_now(v_n.workspace_id)
       order by s.starts_at, b.id
    loop
      perform public.session_cancel_core(v_n.workspace_id, md5('session_withdrawal:' || v_booking::text)::uuid, v_booking);
      -- late is judged by when the notice came, not by when the business got to it: in time, the session goes back
      if v_deadline is null or v_n.received_at <= v_deadline then
        perform public.session_entitlement_give_back(v_n.workspace_id, v_booking);
      end if;
      -- given back unless the cancellation was late and costs the session here
      if not exists (select 1 from public.session_entitlement_uses u where u.booking_id = v_booking and u.state = 'used') then
        v_back := v_back + 1;
      end if;
    end loop;
    update public.session_entitlements e set state = 'revoked', revision = e.revision + 1
     where e.id = v_n.entitlement_id and e.state <> 'revoked';
  exception when raise_exception or integrity_constraint_violation or data_exception or sqlstate 'DKI01' or sqlstate 'DKI03'
              or sqlstate 'DKN01' or sqlstate 'DKO03' or sqlstate 'DKO08' or sqlstate 'DKO09' or sqlstate 'DKO10' then
    insert into public.session_withdrawal_steps (workspace_id, notice_id, account_id, step, reason)
    values (v_n.workspace_id, v_n.id, v_n.account_id, 'credit_open', 'failed');
    return;
  end;

  select * into strict v_e from public.session_entitlements e where e.id = v_n.entitlement_id;
  select coalesce(sum(u.units), 0)::int into v_used from public.session_entitlement_uses u
   where u.entitlement_id = v_e.id and u.state = 'used';
  v_total := (v_e.product ->> 'sessions')::int;
  if exists (select 1 from public.invoices c where c.credit_of_invoice_id = v_n.invoice_id and c.voided_at is null) then
    -- somebody credited part of it before, for a reason only they know: never credited twice by the app
    insert into public.session_withdrawal_steps (workspace_id, notice_id, account_id, step, reason, given_back, used)
    values (v_n.workspace_id, v_n.id, v_n.account_id, 'credit_open', 'credited_before', v_back, v_used);
    return;
  elsif v_used > 0 and v_total is null then
    -- a membership has no price per visit, so what a used one is worth is a person's decision
    insert into public.session_withdrawal_steps (workspace_id, notice_id, account_id, step, reason, given_back, used)
    values (v_n.workspace_id, v_n.id, v_n.account_id, 'credit_open', 'membership_used', v_back, v_used);
    return;
  elsif v_used > 0 and v_used >= v_total then
    insert into public.session_withdrawal_steps (workspace_id, notice_id, account_id, step, given_back, used)
    values (v_n.workspace_id, v_n.id, v_n.account_id, 'nothing_due', v_back, v_used);
    return;
  end if;
  select * into strict v_inv from public.invoices i where i.id = v_n.invoice_id;
  if p_by.id is not null then
    v_actor := p_by;
  else
    select * into v_actor from public.members m where m.id = v_inv.issuer_member_id;
  end if;
  begin
    -- the invoice has one line, one pass: the share not used is a quantity of it
    v_credit := public.invoice_credit_note_lines_core(v_n.workspace_id, v_n.invoice_id,
      md5('session_withdrawal_credit:' || v_n.id::text)::uuid,
      jsonb_build_array(jsonb_build_object('line_id', v_inv.lines #>> '{0,commercial,line_id}', 'quantity',
        case when v_used = 0 then '1' else trim_scale(round((v_total - v_used)::numeric / v_total, 6))::text end)), v_actor);
  exception when raise_exception or integrity_constraint_violation or data_exception or sqlstate 'DKI01' or sqlstate 'DKI03' then
    insert into public.session_withdrawal_steps (workspace_id, notice_id, account_id, step, reason, given_back, used)
    values (v_n.workspace_id, v_n.id, v_n.account_id, 'credit_open', 'failed', v_back, v_used);
    return;
  end;
  insert into public.session_withdrawal_steps (workspace_id, notice_id, account_id, step, given_back, used, credit_note_id, credit_minor)
  select v_n.workspace_id, v_n.id, v_n.account_id, 'credited', v_back, v_used, c.id, -c.total_cents
    from public.invoices c where c.id = (v_credit ->> 'invoice_id')::uuid;
end;
$function$
