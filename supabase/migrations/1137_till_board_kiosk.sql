-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (a fourth purpose and its level on the till boards; two new functions; nothing restated)
--
-- #4761 -- a till board may be a kiosk: the wall screen of one level, showing each of its places (the rooms and desks
-- booked as a whole, and the seats) Free or Taken with the booking's time range, and the next booking today. It never
-- shows who booked, as the seat display (1094). The owner binds the board to a level of the business
-- (till_terminal_kiosk_set_v1); the board reads that level with its own proof (till_terminal_kiosk_v1, the service
-- role only). Check-in and booking go through each place's space code the board shows, in the person's own app.
-- A kiosk asks for no cashier: till_terminal_proven refuses every board that is not a till (1089).
-- till_terminal_purpose_set_v1 (1094) needs no change: it refuses a purpose it does not name and clears the place when
-- a kiosk becomes a till or a price tag again; till_terminals_v1 (1094) already names a level as the board's place.
--
-- audience: all row readers (till_terminals has no grant to any client role: only its definer functions read it)

alter table public.till_terminals
  drop constraint till_terminals_purpose_check,
  add constraint till_terminals_purpose_check check (purpose in ('till', 'price_tag', 'seat_display', 'kiosk')),
  drop constraint till_terminals_place_purpose,
  add constraint till_terminals_place_purpose check (
    (place_kind is null) = (place_id is null)
    and (place_id is null or purpose in ('seat_display', 'kiosk'))
    and (purpose <> 'kiosk' or place_kind = 'level'));

-- the owner binds a board to a level of the same business: it becomes that level's kiosk
create or replace function public.till_terminal_kiosk_set_v1(p_terminal_id uuid, p_level_id uuid)
returns boolean
language plpgsql
security definer
set search_path to ''
as $fn$
declare
  v_row public.till_terminals;
begin
  select * into v_row from public.till_terminals where id = p_terminal_id for update;
  if v_row.id is null then
    raise exception 'only the owner connects, approves or removes a till board' using errcode = 'DKN01';
  end if;
  perform public.till_terminal_owner(v_row.workspace_id);
  if v_row.status = 'revoked' then
    return false;
  end if;
  if p_level_id is null or public.till_terminal_place_name(v_row.workspace_id, 'level', p_level_id) is null then
    perform public.refuse('DKL02', '{"reason": "place"}'::jsonb, 'a kiosk shows a level of this business');
  end if;
  if v_row.pending_payment is not null then
    perform public.refuse('DKL02', '{"reason": "pending_payment"}'::jsonb, 'a board keeping a payment stays a till until it is settled');
  end if;
  update public.till_terminal_leases set revoked_at = now(), revoked_reason = 'by_owner', token_ciphertext = null, token_nonce = null
   where terminal_id = v_row.id and revoked_at is null;
  update public.till_terminals set purpose = 'kiosk', tag_item_id = null, place_kind = 'level', place_id = p_level_id
   where id = v_row.id;
  return true;
end;
$fn$;
revoke execute on function public.till_terminal_kiosk_set_v1(uuid, uuid) from public, anon;
grant execute on function public.till_terminal_kiosk_set_v1(uuid, uuid) to authenticated;

-- what a kiosk reads: its level's name, and its places (rooms and desks booked as a whole, then seats; at most 60, by
-- name) each with the booking that holds it now and the next one today, as local times of the business; never who
-- booked. A booking of what holds a place (its desk, room or level) holds it, as the seat display reads it.
create or replace function public.till_terminal_kiosk_v1(p_device_id uuid, p_secret text)
returns jsonb
language plpgsql
security definer
set search_path to ''
as $fn$
declare
  v_row public.till_terminals;
  v_tz text;
  v_name text;
  v_places jsonb;
  v_more boolean;
begin
  if p_device_id is null or coalesce(p_secret, '') !~ '^[0-9a-fA-F]{64}$' then
    return jsonb_build_object('ok', false, 'reason', 'pair_proof_invalid');
  end if;
  select * into v_row from public.till_terminals t
   where t.device_id = p_device_id
     and t.secret_hash = encode(extensions.digest(decode(lower(p_secret), 'hex'), 'sha256'), 'hex')
   order by (t.status = 'paired') desc, t.claimed_at desc
   limit 1;
  if v_row.id is null then
    return jsonb_build_object('ok', false, 'reason', 'pair_proof_invalid');
  elsif v_row.status = 'revoked' then
    return jsonb_build_object('ok', false, 'reason', 'device_revoked');
  elsif v_row.status <> 'paired' then
    return jsonb_build_object('ok', false, 'reason', 'pair_pending');
  elsif not public.feature_effective(v_row.workspace_id, 'counterEmbeddedTerminal') then
    return jsonb_build_object('ok', false, 'reason', 'feature_off');
  elsif v_row.purpose <> 'kiosk' then
    return jsonb_build_object('ok', false, 'reason', 'purpose_other');
  end if;
  update public.till_terminals set last_seen_at = now() where id = v_row.id;
  v_name := public.till_terminal_place_name(v_row.workspace_id, 'level', v_row.place_id);
  if v_name is null then
    return jsonb_build_object('ok', true, 'level', null);
  end if;
  select w.timezone into v_tz from public.workspaces w where w.id = v_row.workspace_id;
  with places as (
    select 1 as rank, 'office'::text as kind, o.id, o.name, null::uuid as seat_id, null::uuid as desk_id, o.id as office_id
      from public.offices o
     where o.workspace_id = v_row.workspace_id and o.level_id = v_row.place_id and o.bookable_as_whole
    union all
    select 2, 'desk', d.id, d.name, null::uuid, d.id, d.office_id
      from public.desks d join public.offices o on o.id = d.office_id
     where d.workspace_id = v_row.workspace_id and o.level_id = v_row.place_id and d.bookable_as_whole
    union all
    select 3, 'seat', s.id, s.name, s.id, s.desk_id, d.office_id
      from public.seats s join public.desks d on d.id = s.desk_id join public.offices o on o.id = d.office_id
     where s.workspace_id = v_row.workspace_id and o.level_id = v_row.place_id),
  shown as (
    select * from places order by rank, name, id limit 60),
  held as (
    select r.starts_at, r.ends_at, r.seat_id, r.desk_id, r.office_id, r.level_id from public.reservations r
     where r.workspace_id = v_row.workspace_id and r.status in ('reserved', 'checked_in') and r.ends_at > now()
       and r.starts_at < (((now() at time zone v_tz)::date + 1)::timestamp at time zone v_tz))
  select coalesce(jsonb_agg(jsonb_build_object(
           'kind', p.kind, 'id', p.id, 'name', p.name,
           'now', (select jsonb_build_object('from', to_char(h.starts_at at time zone v_tz, 'HH24:MI'), 'to', to_char(h.ends_at at time zone v_tz, 'HH24:MI'))
                     from held h
                    where h.starts_at <= now()
                      and (h.seat_id = p.seat_id or h.desk_id = p.desk_id or h.office_id = p.office_id or h.level_id = v_row.place_id)
                    order by h.ends_at desc limit 1),
           'next', (select jsonb_build_object('from', to_char(h.starts_at at time zone v_tz, 'HH24:MI'), 'to', to_char(h.ends_at at time zone v_tz, 'HH24:MI'))
                      from held h
                     where h.starts_at > now()
                       and (h.seat_id = p.seat_id or h.desk_id = p.desk_id or h.office_id = p.office_id or h.level_id = v_row.place_id)
                     order by h.starts_at limit 1))
           order by p.rank, p.name, p.id), '[]'::jsonb),
         (select count(*) > 60 from places)
    into v_places, v_more
    from shown p;
  return jsonb_build_object('ok', true,
    'level', jsonb_build_object('id', v_row.place_id, 'name', v_name, 'workspace_id', v_row.workspace_id),
    'places', v_places, 'more', v_more);
end;
$fn$;
revoke execute on function public.till_terminal_kiosk_v1(uuid, text) from public, anon, authenticated;
grant execute on function public.till_terminal_kiosk_v1(uuid, text) to service_role;

select public.set_deskilo_schema_version(1137);
