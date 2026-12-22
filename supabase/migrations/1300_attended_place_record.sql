-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (no signature an app calls changes; a cancellation refused here is said by every released app as a booking that cannot
--  be cancelled there)
--
-- A class place that was attended keeps its record.
--
--   * A place marked attended or as a no-show is not cancelled, whoever asks: the business corrects the attendance
--     first, then cancels.
--   * Once a class has begun, the person no longer cancels their booked place; the business still may. What the place
--     then costs follows from the attendance and the rules of the business.
--   * The invoice of a place is credited when the business calls the place off, when the person cancelled it in time or
--     the rules make a late cancellation free, and for a no-show the rules make free.
--
-- The refusals are raised after the replay of a request answered before, and after the locks, so a check-in and a
-- cancellation at the same moment are judged one after the other. Refusals: DKO09 attendance_marked, closed.

-- ── 1. the cancellation ─────────────────────────────────────────────────────────────────────────────────────────────
-- Cancels place [p_booking_id] under [p_request_id] and frees it for the next person; the caller checked who may.
-- restates 1238: the two refusals, and nothing given back to the person after the start
create or replace function public.session_cancel_core(p_workspace_id uuid, p_request_id uuid, p_booking_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_done jsonb;
  v_b public.session_bookings;
  v_s public.sessions;
  v_rules jsonb;
  v_late boolean;
  v_side text;
  v_begun boolean;
  v_me uuid;
  v_promoted uuid;
begin
  v_done := public.session_request_begin(p_workspace_id, p_request_id, 'cancel', md5(concat_ws('|', auth.uid(), p_booking_id)));
  if v_done is not null then
    return v_done;
  end if;
  select * into v_b from public.session_bookings b where b.workspace_id = p_workspace_id and b.id = p_booking_id;
  perform pg_advisory_xact_lock(hashtextextended('session_member:' || v_b.member_id::text, 0));
  select * into v_s from public.sessions s where s.workspace_id = p_workspace_id and s.id = v_b.session_id for update;
  select * into v_b from public.session_bookings b where b.id = p_booking_id for update;
  if v_b.state = 'cancelled' then
    return public.session_request_end(p_workspace_id, p_request_id, jsonb_build_object('booking_id', v_b.id,
      'state', 'cancelled', 'late', v_b.cancelled_late, 'side', v_b.cancelled_side, 'replayed', false));
  end if;
  if v_b.state in ('attended', 'no_show') then
    perform public.refuse('DKO09', '{"reason": "attendance_marked"}'::jsonb,
                          'the attendance of this place is marked: it is corrected first');
  end if;
  select r.rules into v_rules from public.session_rule_versions r
   where r.workspace_id = p_workspace_id and r.service_id = v_s.service_id and r.version = v_b.rule_version;
  v_side := public.session_cancel_side(p_workspace_id, v_b.member_id);
  v_begun := v_s.starts_at <= now();
  -- a place only held may still lapse after the start: that runs as the person's side, and gives nothing back below
  if v_side = 'person' and v_begun and v_b.state = 'booked' then
    perform public.refuse('DKO09', '{"reason": "closed"}'::jsonb, 'this class has begun');
  end if;
  -- late is the person's cost: the business that cancels after the deadline has decided it, the person has not
  v_late := v_side = 'person' and v_b.state = 'booked' and v_b.cancel_deadline is not null and now() > v_b.cancel_deadline;
  select m.id into v_me from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid();
  update public.session_bookings
     set state = 'cancelled', waiting_position = null, offered_until = null, held_until = null,
         cancelled_at = now(), cancelled_by = v_me, cancelled_late = v_late, cancelled_side = v_side
   where id = v_b.id;
  if not (v_side = 'person' and v_begun) and (not v_late or coalesce(v_rules ->> 'late_cost', 'credit') = 'nothing') then
    perform public.session_entitlement_give_back(p_workspace_id, v_b.id);
  end if;
  if v_b.state in ('booked', 'held', 'offered') then
    v_promoted := public.session_promote_first(p_workspace_id, v_s.id);
  end if;
  return public.session_request_end(p_workspace_id, p_request_id, jsonb_build_object('booking_id', v_b.id,
    'state', 'cancelled', 'late', v_late, 'side', v_side, 'promoted', v_promoted, 'replayed', false));
end;
$fn$;
revoke execute on function public.session_cancel_core(uuid, uuid, uuid) from public, anon, authenticated;

-- ── 2. the invoice of a place ───────────────────────────────────────────────────────────────────────────────────────
-- Credits the invoice of the class of place [p_booking_id] whole, where the place costs nothing any more: called off by
-- the business (a class called off names no side), cancelled by the person before the start and in time or under rules
-- that make it free, or a no-show under rules that make it free. The credit note is issued in the name of who issued the
-- invoice: the person who cancels holds no such right. A credit note that cannot be written (credit notes switched off,
-- a part credited before) never stops a cancellation: the invoice then stands for the business to credit, and the answer
-- says so.
-- restates 1297: which place has its invoice credited
create or replace function public.session_place_invoice_back(p_workspace_id uuid, p_booking_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_invoice public.invoices;
  v_actor public.members;
begin
  select i.* into v_invoice from public.session_bookings b join public.invoices i on i.id = b.paid_ref
    join public.sessions s on s.workspace_id = b.workspace_id and s.id = b.session_id
    left join public.session_rule_versions r
      on r.workspace_id = b.workspace_id and r.service_id = s.service_id and r.version = b.rule_version
   where b.workspace_id = p_workspace_id and b.id = p_booking_id and b.paid_kind = 'invoice' and i.voided_at is null
     and case b.state
           when 'cancelled' then b.cancelled_side is distinct from 'person'
             or (b.cancelled_at < s.starts_at
                 and (not coalesce(b.cancelled_late, false) or coalesce(r.rules ->> 'late_cost', 'credit') = 'nothing'))
           when 'no_show' then coalesce(r.rules ->> 'no_show_cost', 'credit') = 'nothing'
           else false end;
  if v_invoice.id is null or (public.session_place_paid_by(p_booking_id) ->> 'credited')::boolean then
    return jsonb_build_object('given_back', false);
  end if;
  select * into v_actor from public.members m where m.id = v_invoice.issuer_member_id;
  begin
    return jsonb_build_object('given_back', true, 'credit_note_id',
      public.invoice_credit_note_whole_core(p_workspace_id, v_invoice.id, v_actor,
                                            md5('place_invoice_back:' || v_invoice.id::text)::uuid));
  exception when raise_exception or integrity_constraint_violation or data_exception or sqlstate 'DKI01' or sqlstate 'DKI03'
              or sqlstate 'DKI04' then
    return jsonb_build_object('given_back', false, 'credit_open', true);
  end;
end;
$fn$;
revoke execute on function public.session_place_invoice_back(uuid, uuid) from public, anon, authenticated;

-- ── 3. a withdrawal that meets a check-in ───────────────────────────────────────────────────────────────────────────
-- session_withdrawal_follow: somebody checked in while the withdrawal is followed leaves it to the business, as any other
-- cancellation that does not go through; the notice itself is kept.
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public, anon;
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.session_withdrawal_follow(uuid, public.members)'::regprocedure),
    $o$or sqlstate 'DKO08' or sqlstate 'DKO10' then$o$,
    $n$or sqlstate 'DKO08' or sqlstate 'DKO09' or sqlstate 'DKO10' then$n$);
  if v_def is null then
    raise exception '1300: the session_withdrawal_follow anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

select public.set_deskilo_schema_version(1300);
