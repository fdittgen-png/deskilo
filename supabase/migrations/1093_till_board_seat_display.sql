-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (two columns on the till boards, empty; till_terminal_purpose_set_v1 and till_terminals_v1 restated from 1089)
--
-- #4473 -- a till board may be a seat display: it shows one place of its business (a seat, desk, room or level), its
-- name, Free or Taken with the booking's time range, and the next booking today. It never shows who booked: nothing
-- in the business decides that a booker's name may be shown to passers-by. The owner binds the board to the place
-- (till_terminal_place_set_v1); the board reads that one place with its own proof (till_terminal_seat_v1, the service
-- role only). Check-in and booking go through the place's space code the board shows, in the person's own app.
-- A seat display asks for no cashier: till_terminal_proven refuses every board that is not a till (1089).
--
-- audience: all row readers (till_terminals has no grant to any client role: only its definer functions read it)

alter table public.till_terminals
  add column place_kind text check (place_kind in ('seat', 'desk', 'office', 'level')),
  add column place_id uuid,
  drop constraint till_terminals_purpose_check,
  add constraint till_terminals_purpose_check check (purpose in ('till', 'price_tag', 'seat_display')),
  add constraint till_terminals_place_purpose check ((place_kind is null) = (place_id is null) and (place_id is null or purpose = 'seat_display'));

comment on column public.till_terminals.place_id is
  '#4473 -- the place a seat display shows (place_kind names its table); null until the owner chooses one.';

-- a place's name, when it is one of [p_ws]'s; null otherwise (removed, or another business's)
create or replace function public.till_terminal_place_name(p_ws uuid, p_kind text, p_id uuid)
returns text
language sql
stable
set search_path to ''
as $fn$
  select case p_kind
    when 'seat' then (select s.name from public.seats s where s.workspace_id = p_ws and s.id = p_id)
    when 'desk' then (select d.name from public.desks d where d.workspace_id = p_ws and d.id = p_id)
    when 'office' then (select o.name from public.offices o where o.workspace_id = p_ws and o.id = p_id)
    when 'level' then (select l.name from public.levels l where l.workspace_id = p_ws and l.id = p_id)
  end
$fn$;
revoke execute on function public.till_terminal_place_name(uuid, text, uuid) from public, anon, authenticated;

-- the owner binds a board to a place of the same business: it becomes a seat display
create or replace function public.till_terminal_place_set_v1(p_terminal_id uuid, p_place_kind text, p_place_id uuid)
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
  if p_place_id is null or public.till_terminal_place_name(v_row.workspace_id, p_place_kind, p_place_id) is null then
    perform public.refuse('DKL02', '{"reason": "place"}'::jsonb, 'a seat display shows a place of this business');
  end if;
  if v_row.pending_payment is not null then
    perform public.refuse('DKL02', '{"reason": "pending_payment"}'::jsonb, 'a board keeping a payment stays a till until it is settled');
  end if;
  update public.till_terminal_leases set revoked_at = now(), revoked_reason = 'by_owner', token_ciphertext = null, token_nonce = null
   where terminal_id = v_row.id and revoked_at is null;
  update public.till_terminals set purpose = 'seat_display', tag_item_id = null, place_kind = p_place_kind, place_id = p_place_id
   where id = v_row.id;
  return true;
end;
$fn$;
revoke execute on function public.till_terminal_place_set_v1(uuid, text, uuid) from public, anon;
grant execute on function public.till_terminal_place_set_v1(uuid, text, uuid) to authenticated;

-- what a seat display reads: its place's name and code, the booking that holds it now and the next one today, as
-- local times of the business; never who booked. A booking of what holds the place (its desk, room or level) holds it.
create or replace function public.till_terminal_seat_v1(p_device_id uuid, p_secret text)
returns jsonb
language plpgsql
security definer
set search_path to ''
as $fn$
declare
  v_row public.till_terminals;
  v_tz text;
  v_name text;
  v_seat uuid; v_desk uuid; v_office uuid; v_level uuid;
  v_now jsonb;
  v_next jsonb;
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
  elsif v_row.purpose <> 'seat_display' then
    return jsonb_build_object('ok', false, 'reason', 'purpose_other');
  end if;
  update public.till_terminals set last_seen_at = now() where id = v_row.id;
  v_name := public.till_terminal_place_name(v_row.workspace_id, v_row.place_kind, v_row.place_id);
  if v_name is null then
    return jsonb_build_object('ok', true, 'place', null);
  end if;
  select w.timezone into v_tz from public.workspaces w where w.id = v_row.workspace_id;
  -- the place and what holds it
  case v_row.place_kind
    when 'seat' then
      select s.id, s.desk_id into v_seat, v_desk from public.seats s where s.id = v_row.place_id;
      select d.office_id into v_office from public.desks d where d.id = v_desk;
      select o.level_id into v_level from public.offices o where o.id = v_office;
    when 'desk' then
      select d.id, d.office_id into v_desk, v_office from public.desks d where d.id = v_row.place_id;
      select o.level_id into v_level from public.offices o where o.id = v_office;
    when 'office' then
      select o.id, o.level_id into v_office, v_level from public.offices o where o.id = v_row.place_id;
    else
      v_level := v_row.place_id;
  end case;
  with held as (
    select r.starts_at, r.ends_at from public.reservations r
     where r.workspace_id = v_row.workspace_id and r.status in ('reserved', 'checked_in') and r.ends_at > now()
       and r.starts_at < (date_trunc('day', now() at time zone v_tz) + interval '1 day') at time zone v_tz
       and (r.seat_id = v_seat or r.desk_id = v_desk or r.office_id = v_office or r.level_id = v_level))
  select
    (select jsonb_build_object('from', to_char(h.starts_at at time zone v_tz, 'HH24:MI'), 'to', to_char(h.ends_at at time zone v_tz, 'HH24:MI'))
       from held h where h.starts_at <= now() order by h.ends_at desc limit 1),
    (select jsonb_build_object('from', to_char(h.starts_at at time zone v_tz, 'HH24:MI'), 'to', to_char(h.ends_at at time zone v_tz, 'HH24:MI'))
       from held h where h.starts_at > now() order by h.starts_at limit 1)
    into v_now, v_next;
  return jsonb_build_object('ok', true,
    'place', jsonb_build_object('kind', v_row.place_kind, 'id', v_row.place_id, 'name', v_name, 'workspace_id', v_row.workspace_id),
    'now', v_now, 'next', v_next);
end;
$fn$;
revoke execute on function public.till_terminal_seat_v1(uuid, text) from public, anon, authenticated;
grant execute on function public.till_terminal_seat_v1(uuid, text) to service_role;

-- a till or a price tag shows no place
-- restates 1089 (till_terminal_purpose_set_v1, its definition at 1089): the place cleared with the purpose
CREATE OR REPLACE FUNCTION public.till_terminal_purpose_set_v1(p_terminal_id uuid, p_purpose text, p_item_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
  if p_purpose is null or p_purpose not in ('till', 'price_tag') or (p_purpose = 'till' and p_item_id is not null) then
    perform public.refuse('DKL02', '{"reason": "purpose"}'::jsonb, 'a board is a till, or a price tag of one item');
  end if;
  if p_item_id is not null and not exists (
       select 1 from public.services s
        where s.workspace_id = v_row.workspace_id and s.id = p_item_id and s.active and s.sellable) then
    perform public.refuse('DKL02', '{"reason": "item"}'::jsonb, 'a price tag shows an item this business sells');
  end if;
  if p_purpose = 'price_tag' and v_row.pending_payment is not null then
    perform public.refuse('DKL02', '{"reason": "pending_payment"}'::jsonb, 'a board keeping a payment stays a till until it is settled');
  end if;
  if p_purpose = 'price_tag' then
    update public.till_terminal_leases set revoked_at = now(), revoked_reason = 'by_owner', token_ciphertext = null, token_nonce = null
     where terminal_id = v_row.id and revoked_at is null;
  end if;
  update public.till_terminals set purpose = p_purpose, tag_item_id = p_item_id, place_kind = null, place_id = null where id = v_row.id;
  return true;
end;
$function$;

revoke execute on function public.till_terminal_purpose_set_v1(uuid, text, uuid) from public, anon;
grant execute on function public.till_terminal_purpose_set_v1(uuid, text, uuid) to authenticated;

-- the owner's list names each seat display's place
-- restates 1089 (till_terminals_v1, its definition at 1089): the place added to each row
CREATE OR REPLACE FUNCTION public.till_terminals_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  perform public.command_actor(p_workspace_id, 'workspaceSettings', 'counterEmbeddedTerminal',
    'not allowed to see the till boards', 'till boards are off in this business');
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'id', d.id, 'till_id', d.till_id, 'till_name', t.name, 'device_id', d.device_id,
             'board_profile', d.board_profile, 'fingerprint', d.fingerprint, 'firmware', d.firmware,
             'status', d.status, 'claimed_at', d.claimed_at, 'approved_at', d.approved_at,
             'last_seen_at', d.last_seen_at,
             'cashier_asked', d.status = 'paired' and public.till_terminal_cashier_asked(d.id),
             'lease', public.till_terminal_lease_shown(public.till_terminal_current_lease(d.id)),
             'pending', case when d.pending_payment is null then null
                             else d.pending_payment || jsonb_build_object('since', d.pending_since) end,
             'purpose', d.purpose, 'tag_item_id', d.tag_item_id,
             'tag_item_name', (select s.name from public.services s where s.workspace_id = d.workspace_id and s.id = d.tag_item_id),
             'place_kind', d.place_kind, 'place_id', d.place_id,
             'place_name', public.till_terminal_place_name(d.workspace_id, d.place_kind, d.place_id))
             order by d.claimed_at desc, d.id)
      from public.till_terminals d
      join public.counter_tills t on t.workspace_id = d.workspace_id and t.id = d.till_id
     where d.workspace_id = p_workspace_id and d.status <> 'revoked'), '[]'::jsonb);
end;
$function$;

revoke execute on function public.till_terminals_v1(uuid) from public, anon;
grant execute on function public.till_terminals_v1(uuid) to authenticated;

select public.set_deskilo_schema_version(1093);
