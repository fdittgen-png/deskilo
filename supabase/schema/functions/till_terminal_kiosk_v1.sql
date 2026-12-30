-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.till_terminal_kiosk_v1(p_device_id uuid, p_secret text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
  update public.till_terminals set last_seen_at = now() where id = v_row.id; -- real time: when the device was last heard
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
     where r.workspace_id = v_row.workspace_id and r.status in ('reserved', 'checked_in') and r.ends_at > public.business_now(v_row.workspace_id)
       and r.starts_at < (((public.business_now(v_row.workspace_id) at time zone v_tz)::date + 1)::timestamp at time zone v_tz))
  select coalesce(jsonb_agg(jsonb_build_object(
           'kind', p.kind, 'id', p.id, 'name', p.name,
           'now', (select jsonb_build_object('from', to_char(h.starts_at at time zone v_tz, 'HH24:MI'), 'to', to_char(h.ends_at at time zone v_tz, 'HH24:MI'))
                     from held h
                    where h.starts_at <= public.business_now(v_row.workspace_id)
                      and (h.seat_id = p.seat_id or h.desk_id = p.desk_id or h.office_id = p.office_id or h.level_id = v_row.place_id)
                    order by h.ends_at desc limit 1),
           'next', (select jsonb_build_object('from', to_char(h.starts_at at time zone v_tz, 'HH24:MI'), 'to', to_char(h.ends_at at time zone v_tz, 'HH24:MI'))
                      from held h
                     where h.starts_at > public.business_now(v_row.workspace_id)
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
$function$
