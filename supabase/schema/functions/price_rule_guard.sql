-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.price_rule_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_row jsonb := to_jsonb(new);
  v_kind text;
  v_id uuid;
begin
  select k, (v_row ->> (k || '_id'))::uuid into v_kind, v_id
    from unnest(array['level', 'office', 'desk', 'seat', 'session_room']) k where v_row ->> (k || '_id') is not null;
  if v_kind is not null and not public.price_rule_place_ours(new.workspace_id, v_kind, v_id) then
    raise exception 'the place is not of this business' using errcode = 'DKK41', detail = 'price_rule_place_unknown';
  end if;
  if tg_table_name <> 'price_rule_lines' then return new; end if;
  if new.practitioner_id is not null and not exists (select 1 from public.session_practitioners p
       where p.workspace_id = new.workspace_id and p.id = new.practitioner_id) then
    raise exception 'the practitioner is not of this business' using errcode = 'DKK41', detail = 'price_rule_place_unknown';
  end if;
  if new.active then
    perform pg_advisory_xact_lock(hashtextextended('price_rule_lines:' || coalesce(new.product_id, new.level_id,
                                                   new.office_id, new.desk_id, new.seat_id, new.session_room_id)::text || ':' || new.unit, 0));
    if exists (select 1 from public.price_rule_lines o
                where o.id <> new.id and o.active and o.unit = new.unit
                  and (o.product_id, o.level_id, o.office_id, o.desk_id, o.seat_id, o.session_room_id, o.practitioner_id)
                      is not distinct from (new.product_id, new.level_id, new.office_id, new.desk_id, new.seat_id,
                                            new.session_room_id, new.practitioner_id)
                  and int4range(o.from_units, o.to_units + 1) && int4range(new.from_units, new.to_units + 1)) then
      raise exception 'the bands of one place and unit overlap' using errcode = 'DKK42', detail = 'price_band_overlap';
    end if;
  end if;
  return new;
end;
$function$
