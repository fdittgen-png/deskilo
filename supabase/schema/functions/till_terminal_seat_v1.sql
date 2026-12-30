-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.till_terminal_seat_v1(p_device_id uuid, p_secret text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
  update public.till_terminals set last_seen_at = now() where id = v_row.id; -- real time: when the device was last heard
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
     where r.workspace_id = v_row.workspace_id and r.status in ('reserved', 'checked_in') and r.ends_at > public.business_now(v_row.workspace_id)
       and r.starts_at < (((public.business_now(v_row.workspace_id) at time zone v_tz)::date + 1)::timestamp at time zone v_tz)
       and (r.seat_id = v_seat or r.desk_id = v_desk or r.office_id = v_office or r.level_id = v_level))
  select
    (select jsonb_build_object('from', to_char(h.starts_at at time zone v_tz, 'HH24:MI'), 'to', to_char(h.ends_at at time zone v_tz, 'HH24:MI'))
       from held h where h.starts_at <= public.business_now(v_row.workspace_id) order by h.ends_at desc limit 1),
    (select jsonb_build_object('from', to_char(h.starts_at at time zone v_tz, 'HH24:MI'), 'to', to_char(h.ends_at at time zone v_tz, 'HH24:MI'))
       from held h where h.starts_at > public.business_now(v_row.workspace_id) order by h.starts_at limit 1)
    into v_now, v_next;
  return jsonb_build_object('ok', true,
    'place', jsonb_build_object('kind', v_row.place_kind, 'id', v_row.place_id, 'name', v_name, 'workspace_id', v_row.workspace_id),
    'now', v_now, 'next', v_next);
end;
$function$
