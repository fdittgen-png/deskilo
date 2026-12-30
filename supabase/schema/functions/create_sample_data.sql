-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.create_sample_data(p_workspace_id uuid, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  w public.workspaces;
  v_batch public.sample_data_batches;
  v_first text[] := array['Camille', 'Lukas', 'Sofia', 'Lucía', 'Noah', 'Emma'];
  v_last text[] := array['Martin', 'Becker', 'Rossi', 'García', 'Dubois', 'Wilson'];
  v_presets int[];
  v_open int[];
  v_seats uuid[];
  v_members uuid[] := '{}';
  v_reservations uuid[] := '{}';
  v_identity jsonb;
  v_member uuid;
  v_person uuid;
  v_pct int;
  v_fee int;
  v_res uuid;
  v_seat uuid;
  v_day date;
  v_today date;
  v_start int;
  v_half int;
  v_end int;
  v_tz text;
  v_from timestamptz;
  v_to timestamptz;
  v_ledger uuid;
  d int;
  i int;
begin
  perform public.sample_data_guard(p_workspace_id);
  if p_request_id is null then
    raise exception 'a request id is required' using errcode = '22023';
  end if;
  select * into w from public.workspaces where id = p_workspace_id;
  if w.id is null then
    raise exception 'no such workspace' using errcode = '22023';
  end if;
  if w.environment <> 'dev' then
    raise exception 'sample data lives only in a test space, never in a production one'
      using errcode = '22023';
  end if;
  if not public.feature_effective(p_workspace_id, 'setupGuide') then
    raise exception 'the setupGuide feature is off' using errcode = '42501';
  end if;
  perform pg_advisory_xact_lock(hashtextextended('sample-data:' || p_workspace_id::text, 2872));

  -- Activating twice is safe: the open batch, or the batch this request
  -- already made, is the answer.
  select * into v_batch from public.sample_data_batches b
   where b.workspace_id = p_workspace_id
     and (b.cleared_at is null or b.request_id = p_request_id)
   order by (b.cleared_at is null) desc limit 1;
  if v_batch.id is not null then
    return public.sample_data_json(v_batch);
  end if;

  insert into public.sample_data_batches (workspace_id, request_id, created_by)
  values (p_workspace_id, p_request_id, auth.uid())
  returning * into v_batch;

  -- The space's own subscription levels, opening days and hours.
  select coalesce(array_agg(x::int order by x::int) filter (where x::int > 0), '{}')
    into v_presets
    from jsonb_array_elements_text(case when jsonb_typeof(w.subscription_levels->'enabled_presets') = 'array'
                                        then w.subscription_levels->'enabled_presets' else '[]'::jsonb end) x;
  if cardinality(v_presets) = 0 then v_presets := array[100]; end if;
  v_open := coalesce((select array_agg(x::int) from jsonb_array_elements_text(
                        case when jsonb_typeof(w.booking_rules->'open_weekdays') = 'array'
                             then w.booking_rules->'open_weekdays' else '[]'::jsonb end) x),
                     array[1, 2, 3, 4, 5]);
  if cardinality(v_open) = 0 then v_open := array[1, 2, 3, 4, 5]; end if;
  select m.work_start, m.half_boundary, m.work_end, m.tz into v_start, v_half, v_end, v_tz
    from public.mcp_booking_period_minutes(p_workspace_id) m;
  v_tz := coalesce(v_tz, 'UTC');
  v_today := (public.business_now(p_workspace_id) at time zone v_tz)::date;

  -- Its own places: ordinary seats on its own levels, outside rented rooms.
  v_seats := array(
    select s.id from public.seats s
      join public.desks dk on dk.id = s.desk_id
      join public.offices o on o.id = dk.office_id
      left join public.levels l on l.id = o.level_id
     where s.workspace_id = p_workspace_id
       and coalesce(s.resource_kind, 'seat') = 'seat'
       and coalesce(l.kind, 'own') = 'own'
       and not exists (select 1 from public.room_rentals r where r.office_id = o.id)
     order by o.name, dk.name, s.name, s.id);

  -- The members: managed profiles without an account, an e-mail or a number.
  for i in 1 .. cardinality(v_first) loop
    v_pct := v_presets[1 + (i - 1) % cardinality(v_presets)];
    v_identity := jsonb_build_object('first_name', v_first[i], 'last_name', v_last[i]);
    insert into public.members
      (workspace_id, user_id, is_admin, status, managed_identity, managed_by,
       managed_name, origin, subscription_pct)
    values (p_workspace_id, null, false, 'active', public.managed_identity_public(v_identity),
            auth.uid(), public.managed_identity_name(v_identity), 'delegated', v_pct)
    returning id, person_id into v_member, v_person;
    insert into public.managed_identities (member_id, workspace_id, identity)
    values (v_member, p_workspace_id, v_identity);
    insert into public.sample_data_records (batch_id, workspace_id, table_name, record_id)
    values (v_batch.id, p_workspace_id, 'members', v_member),
           (v_batch.id, p_workspace_id, 'managed_identities', v_member),
           (v_batch.id, p_workspace_id, 'directory_people', v_person);
    v_members := v_members || v_member;

    -- Every second member paid last month's subscription at its fee band.
    if i % 2 = 1 then
      select b.fee_cents into v_fee from public.fee_bands b
       where b.workspace_id = p_workspace_id and b.from_pct < v_pct and v_pct <= b.to_pct
       order by b.from_pct limit 1;
      if coalesce(v_fee, 0) > 0 then
        insert into public.ledger_entries
          (workspace_id, member_id, kind, category, amount_cents, description, period, occurred_on)
        values (p_workspace_id, v_member, 'credit', 'payment', v_fee, '',
                to_char(v_today - interval '1 month', 'YYYY-MM'),
                least(v_today, date_trunc('month', v_today)::date + 4))
        returning id into v_ledger;
        insert into public.sample_data_records (batch_id, workspace_id, table_name, record_id)
        values (v_batch.id, p_workspace_id, 'ledger_entries', v_ledger);
      end if;
    end if;
  end loop;

  -- Their bookings, two weeks back and two weeks ahead, on open days only.
  if cardinality(v_seats) > 0 then
    for d in -14 .. 14 loop
      v_day := v_today + d;
      continue when not (extract(isodow from v_day)::int = any(v_open));
      continue when exists (select 1 from public.closure_days c
                             where c.workspace_id = p_workspace_id and c.day = v_day);
      for i in 1 .. cardinality(v_members) loop
        continue when (d + 14 + i) % 3 <> 0;
        v_seat := v_seats[1 + ((d + 14) * cardinality(v_members) + i) % cardinality(v_seats)];
        v_from := (v_day + make_interval(mins => v_start)) at time zone v_tz;
        v_to := (v_day + make_interval(mins => case when (d + i) % 2 = 0 then v_end else v_half end))
                  at time zone v_tz;
        continue when v_to <= v_from;
        continue when exists (select 1 from public.reservations r
                               where r.seat_id = v_seat
                                 and r.status in ('reserved', 'checked_in', 'completed')
                                 and tstzrange(r.starts_at, r.ends_at) && tstzrange(v_from, v_to));
        begin
          insert into public.reservations
            (workspace_id, seat_id, member_id, starts_at, ends_at, status, checked_in_at, checked_out_at)
          values (p_workspace_id, v_seat, v_members[i], v_from, v_to,
                  case when v_to <= public.business_now(p_workspace_id) then 'completed' else 'reserved' end,
                  case when v_to <= public.business_now(p_workspace_id) then v_from end,
                  case when v_to <= public.business_now(p_workspace_id) then v_to end)
          returning id into v_res;
          v_reservations := v_reservations || v_res;
        exception when raise_exception or exclusion_violation or unique_violation
      -- #3810: a booking refusal carries its DKK code (0739).
      or sqlstate 'DKK01' or sqlstate 'DKK02' or sqlstate 'DKK03' or sqlstate 'DKK04' or sqlstate 'DKK05' or sqlstate 'DKK06' or sqlstate 'DKK07' or sqlstate 'DKK08' or sqlstate 'DKK09' or sqlstate 'DKK10' or sqlstate 'DKK11' or sqlstate 'DKK12' or sqlstate 'DKK13' or sqlstate 'DKK15' or sqlstate 'DKK16' or sqlstate 'DKK17' or sqlstate 'DKK18' or sqlstate 'DKK19' or sqlstate 'DKK20' or sqlstate 'DKK21' or sqlstate 'DKK22' or sqlstate 'DKK23' or sqlstate 'DKK25' or sqlstate 'DKK26' or sqlstate 'DKK27' or sqlstate 'DKK28' or sqlstate 'DKK29' or sqlstate 'DKK30' or sqlstate 'DKK31' or sqlstate 'DKK32' or sqlstate 'DKK33' or sqlstate 'DKK34' or sqlstate 'DKK35' or sqlstate 'DKK36'
      -- #3811: an invoicing refusal carries its code (0742).
      or sqlstate 'DKI01' or sqlstate 'DKI03' or sqlstate 'DKI04' or sqlstate 'DKI05' or sqlstate 'DKI06' or sqlstate 'DKI07' or sqlstate 'DKD01'
      -- #3821: a permission refusal carries its code (0745).
      or sqlstate 'DKN01' then
          -- A place the space's own rules refuse (blocked, held by a whole
          -- room or level booking) is simply not used.
          null;
        end;
      end loop;
    end loop;
  end if;
  insert into public.sample_data_records (batch_id, workspace_id, table_name, record_id)
  select v_batch.id, p_workspace_id, 'reservations', unnest(v_reservations);

  -- What the triggers wrote for those rows belongs to the batch too.
  insert into public.sample_data_records (batch_id, workspace_id, table_name, record_id)
  select v_batch.id, p_workspace_id, t.name, t.id from (
    select 'events' as name, e.id from public.events e
     where e.workspace_id = p_workspace_id
       and (e.reservation_id = any(v_reservations) or e.subject_member_id = any(v_members)
            or e.actor_member_id = any(v_members))
    union
    select 'reservation_target_history', h.id from public.reservation_target_history h
     where h.reservation_id = any(v_reservations)
    union
    select 'member_credit_uses', u.id from public.member_credit_uses u
     where u.reservation_id = any(v_reservations)
    union
    select 'reservation_charges', c.id from public.reservation_charges c
     where c.workspace_id = p_workspace_id
       and (c.reservation_id = any(v_reservations) or c.member_id = any(v_members))
    union
    select 'ledger_entries', l.id from public.ledger_entries l
     where l.workspace_id = p_workspace_id and l.member_id = any(v_members)) t
  on conflict (batch_id, table_name, record_id) do nothing;

  update public.sample_data_batches b
     set counts = coalesce((select jsonb_object_agg(x.table_name, x.n) from (
                    select r.table_name, count(*) as n from public.sample_data_records r
                     where r.batch_id = b.id group by r.table_name) x), '{}'::jsonb)
   where b.id = v_batch.id
  returning * into v_batch;
  return public.sample_data_json(v_batch);
end;
$function$
