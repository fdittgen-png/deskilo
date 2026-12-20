-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_cancel_for_business_v1(p_workspace_id uuid, p_request_id uuid, p_booking_id uuid, p_compensation_minor bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_member uuid;
  v_state text;
  v_prior jsonb;
  v_out jsonb;
  v_d public.session_deposits;
  v_actor public.members;
  v_invoice uuid;
begin
  if not public.feature_effective(p_workspace_id, 'sessions') then
    perform public.refuse('DKN01', null, 'the sessions are off');
  end if;
  select b.member_id, b.state into v_member, v_state from public.session_bookings b
   where b.workspace_id = p_workspace_id and b.id = p_booking_id;
  if p_request_id is null or v_member is null or not public.session_may_act_for(p_workspace_id, v_member)
     or public.session_cancel_side(p_workspace_id, v_member) <> 'business' then
    perform public.refuse('DKO09', '{"reason": "unknown"}'::jsonb, 'no such booking');
  end if;
  -- this request answered before, under the digest session_cancel_core writes: a replay, which never issues anything
  select r.outcome into v_prior from public.session_requests r
   where r.workspace_id = p_workspace_id and r.request_id = p_request_id and r.operation = 'cancel'
     and r.digest = md5(concat_ws('|', auth.uid(), p_booking_id)) and r.outcome is not null
   for update;
  if v_prior is not null then
    -- the amount is part of what was asked: another amount under the same request id is another request
    if v_prior ->> 'side' is distinct from 'business'
       or coalesce((v_prior ->> 'compensation_minor')::bigint, -1) <> coalesce(p_compensation_minor, 0) then
      perform public.refuse('DKO10', null, 'this request id already holds another request');
    end if;
    return v_prior || '{"replayed": true}'::jsonb;
  end if;
  -- a booking already cancelled (by the person, or by another request) is no longer the business's to cancel
  if v_state = 'cancelled' then
    perform public.refuse('DKO09', '{"reason": "unknown"}'::jsonb, 'no such booking');
  end if;
  v_out := public.session_cancel_core(p_workspace_id, p_request_id, p_booking_id);
  if coalesce(p_compensation_minor, 0) <> 0 then
    select * into v_d from public.session_deposits d
     where d.workspace_id = p_workspace_id and d.booking_id = p_booking_id for update;
    -- owed only for a cancellation this request made as the business, after which a paid deposit was returned
    -- (1196's trigger)
    if p_compensation_minor < 0 or v_out ->> 'side' is distinct from 'business'
       or (select b.cancelled_side from public.session_bookings b where b.id = p_booking_id) is distinct from 'business'
       or v_d.id is null or v_d.outcome is distinct from 'returned' or v_d.compensation_invoice_id is not null
       or p_compensation_minor > v_d.amount_minor
       or not public.deposit_is_arrhes(p_workspace_id)
       or not public.has_permission(p_workspace_id, 'issueInvoices')
       or not public.feature_effective(p_workspace_id, 'invoiceCreditNotes') then
      perform public.refuse('DKO08', '{"reason": "compensation"}'::jsonb,
                            'a compensation is owed only on paid arrhes, at most their amount, by whoever issues invoices');
    end if;
    select m.* into v_actor from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid();
    v_invoice := public.session_deposit_compensation_issue(v_d, v_actor, p_compensation_minor);
    update public.session_deposits set compensation_invoice_id = v_invoice where id = v_d.id;
  end if;
  -- the request keeps the amount it was sent with and what it issued, for its replay
  return public.session_request_end(p_workspace_id, p_request_id, v_out - 'replayed'
    || jsonb_build_object('replayed', false, 'compensation_minor', coalesce(p_compensation_minor, 0),
                          'compensation_invoice_id', v_invoice));
end;
$function$
