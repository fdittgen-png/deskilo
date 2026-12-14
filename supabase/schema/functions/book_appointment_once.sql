-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.book_appointment_once(p_workspace_id uuid, p_request_id uuid, p_service_id uuid, p_practitioner_id uuid, p_starts_at timestamp with time zone, p_member_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_done jsonb;
  v_ws public.workspaces;
  v_t record;
  f record;
  r record;
  v_price bigint;
  v_percent int;
  v_deposit bigint := 0;
  v_hold_until timestamptz;
  v_max int;
  v_actor public.members;
  v_s public.sessions;
  v_b public.session_bookings;
  v_d public.session_deposits;
begin
  if not public.feature_effective(p_workspace_id, 'sessionAppointments') then
    perform public.refuse('DKN01', null, 'the appointments are off');
  end if;
  if p_request_id is null or p_service_id is null or p_starts_at is null or p_member_id is null
     or not public.session_may_act_for(p_workspace_id, p_member_id) then
    perform public.refuse('DKO08', '{"reason": "not_allowed"}'::jsonb, 'not allowed to book for this person');
  end if;
  v_done := public.session_request_begin(p_workspace_id, p_request_id, 'book',
    md5(concat_ws('|', 'appointment', auth.uid(), p_service_id, coalesce(p_practitioner_id::text, 'anyone'), p_starts_at,
                  p_member_id)));
  if v_done is not null then
    return v_done;
  end if;
  select * into v_ws from public.workspaces w where w.id = p_workspace_id;
  select * into v_t from public.session_appointment_times(p_workspace_id, p_service_id);
  if v_t.duration_minutes is null then
    perform public.refuse('DKO08', '{"reason": "not_bookable"}'::jsonb, 'this service is not booked as an appointment');
  end if;
  -- the price as it stands now, and the deposit it asks: refused before anything is written where none can be invoiced
  select s.price_cents, coalesce(s.session_deposit_percent,
                                 (public.setting_value(p_workspace_id, 'sessions.appointment_deposit_percent') #>> '{}')::int)
    into v_price, v_percent
    from public.services s where s.workspace_id = p_workspace_id and s.id = p_service_id;
  v_deposit := round(coalesce(v_price, 0) * coalesce(v_percent, 0) / 100.0)::bigint;
  if v_deposit > 0 then
    if not public.deposit_invoice_supported(v_ws.country_code) then
      perform public.refuse('DKO08', '{"reason": "deposit_unsupported", "missing": "country"}'::jsonb,
                            'a deposit is not invoiced in this country');
    end if;
    if not public.feature_effective(p_workspace_id, 'invoiceCreditNotes') then
      perform public.refuse('DKO08', '{"reason": "deposit_unsupported", "missing": "features"}'::jsonb,
                            'a deposit needs the invoices without a month and their credit notes');
    end if;
    -- the hold ends before the free cancellation does: a time held and let lapse costs what a late cancellation costs
    v_hold_until := now() + make_interval(mins =>
                      (public.setting_value(p_workspace_id, 'sessions.appointment_hold_minutes') #>> '{}')::int);
    if v_hold_until > p_starts_at - make_interval(hours =>
                        (public.session_booking_rules(p_workspace_id, p_service_id) ->> 'cancel_hours')::int) then
      perform public.refuse('DKO08', '{"reason": "deposit_too_late"}'::jsonb,
                            'a time that asks a deposit is held only until its free cancellation ends');
    end if;
    -- at most sessions.appointment_max_unpaid_deposits unpaid deposits per person, under the person's lock S3's core
    -- takes too
    perform pg_advisory_xact_lock(hashtextextended('session_member:' || p_member_id::text, 0));
    v_max := (public.setting_value(p_workspace_id, 'sessions.appointment_max_unpaid_deposits') #>> '{}')::int;
    if (select count(*) from public.session_deposits d join public.session_bookings b on b.id = d.booking_id
         where d.workspace_id = p_workspace_id and b.member_id = p_member_id and d.state = 'held') >= v_max then
      perform public.refuse('DKO08', jsonb_build_object('reason', 'deposit_pending', 'max', v_max),
                            'this person holds as many unpaid deposits as the business allows');
    end if;
    -- the deposit invoice is issued on this person's action: its issuer is who books, as a sale's is who sells
    select * into v_actor from public.members m
     where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
    if v_actor.id is null then
      perform public.refuse('DKO08', '{"reason": "not_allowed"}'::jsonb, 'not allowed to book for this person');
    end if;
  end if;
  <<practitioners>>
  for f in
    select x.practitioner_id, x.starts_at, x.ends_at
      from public.session_free_times_core(p_workspace_id, p_service_id, p_practitioner_id,
                                          (p_starts_at at time zone v_ws.timezone)::date) x
     where x.starts_at = p_starts_at
     order by x.rank
  loop
    for r in
      select rm.id, rm.name from public.session_rooms rm join public.services s on s.workspace_id = rm.workspace_id and s.id = p_service_id
       where rm.workspace_id = p_workspace_id and rm.retired_at is null and coalesce(s.delivery, 'on_site') <> 'online'
         and (s.room_kind is null or lower(btrim(rm.kind)) = lower(btrim(s.room_kind)))
      union all
      select null::uuid, null::text from public.services s
       where s.workspace_id = p_workspace_id and s.id = p_service_id and s.delivery = 'online'
      order by 2 nulls first, 1
    loop
      begin
        insert into public.sessions (workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at,
                                     buffer_before_minutes, buffer_after_minutes, occupied, capacity, origin, state)
        values (p_workspace_id, p_service_id, f.practitioner_id, r.id, f.starts_at, f.ends_at, v_t.buffer_before,
                v_t.buffer_after, tstzrange(f.starts_at, f.starts_at, '[)'), 1, 'appointment', 'scheduled')
        returning * into v_s;
        exit practitioners;
      exception when exclusion_violation or sqlstate 'DKO02' or sqlstate 'DKO15' then
        -- taken meanwhile (another booking committed first, or a place booking holds the room): the next one
        v_s := null;
      end;
    end loop;
  end loop;
  if v_s.id is null then
    perform public.refuse('DKO08', jsonb_build_object('reason', 'taken',
      'next', public.session_next_free_times(p_workspace_id, p_service_id, p_practitioner_id, p_starts_at, 5)),
      'this time is not free');
  end if;
  v_b := public.session_book_core(p_workspace_id, v_s.id, p_member_id, false);
  -- the price is frozen once the booking is made: S3's core takes a pass for a priced session, an appointment is paid
  -- by its invoices
  update public.sessions
     set offered_price_minor = v_price, currency = case when v_price is not null then v_ws.currency_code end,
         state = case when v_deposit > 0 then 'held_for_payment' else state end,
         hold_until = case when v_deposit > 0 then v_hold_until end
   where id = v_s.id
  returning * into v_s;
  if v_deposit > 0 then
    update public.session_bookings set state = 'held', held_until = v_s.hold_until where id = v_b.id returning * into v_b;
    v_d := public.session_deposit_issue(v_s, v_b, v_percent, v_deposit, v_actor);
  end if;
  return public.session_request_end(p_workspace_id, p_request_id, jsonb_strip_nulls(jsonb_build_object(
    'booking_id', v_b.id, 'state', v_b.state, 'held_until', v_b.held_until,
    'session_id', v_s.id, 'practitioner_id', v_s.practitioner_id, 'room_id', v_s.room_id, 'starts_at', v_s.starts_at,
    'ends_at', v_s.ends_at, 'rule_version', v_b.rule_version, 'cancel_deadline', v_b.cancel_deadline,
    'price_minor', v_s.offered_price_minor, 'currency', v_s.currency,
    'deposit', case when v_d.id is not null then jsonb_build_object('deposit_id', v_d.id, 'invoice_id', v_d.invoice_id,
                 'number', (select i.number from public.invoices i where i.id = v_d.invoice_id),
                 'amount_minor', v_d.amount_minor, 'currency', v_d.currency) end))
    || '{"replayed": false}'::jsonb);
end;
$function$
