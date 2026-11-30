-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.merge_floor_plan(p_workspace_id uuid, p_tree jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_l jsonb; v_o jsonb; v_d jsonb; v_s jsonb; v_i jsonb; v_acc text; v_st jsonb;
  v_lid uuid; v_oid uuid; v_did uuid; v_sid uuid; v_aid uuid; v_site uuid;
  v_jobs jsonb := '[]'::jsonb; v_from text; v_to text; v_name text;
  v_kind text; v_area text; v_have_kind text; v_have_area text;
begin
  if p_tree is null or jsonb_typeof(p_tree) <> 'array' then return jsonb_build_object('copy_jobs', v_jobs); end if;
  for v_l in select value from jsonb_array_elements(p_tree) loop
    select id into v_site from public.sites where workspace_id = p_workspace_id and name = v_l->>'site' limit 1;
    select id into v_lid from public.levels where workspace_id = p_workspace_id and name = v_l->>'name' order by created_at limit 1;
    -- the background: the same path under this workspace's prefix
    v_from := coalesce(v_l->>'background_path', '');
    v_to := case when v_from = '' then null else regexp_replace(v_from, '^[^/]+', p_workspace_id::text) end;
    if v_lid is null then
      insert into public.levels (workspace_id, name, sort_order, bookable_as_whole, price_cents, site_id, background_path)
      values (p_workspace_id, v_l->>'name', coalesce((v_l->>'sort_order')::int, 0), coalesce((v_l->>'bookable_as_whole')::boolean, false),
              coalesce((v_l->>'price_cents')::int, 0), v_site, v_to)
      returning id into v_lid;
    else
      update public.levels set sort_order = coalesce((v_l->>'sort_order')::int, sort_order),
        bookable_as_whole = coalesce((v_l->>'bookable_as_whole')::boolean, bookable_as_whole),
        price_cents = coalesce((v_l->>'price_cents')::int, price_cents),
        site_id = coalesce(v_site, site_id),
        background_path = coalesce(v_to, background_path)
       where id = v_lid;
    end if;
    if v_to is not null and v_from <> v_to then
      v_jobs := v_jobs || jsonb_build_object('from', v_from, 'to', v_to);
    end if;
    -- images by their path under the prefix
    for v_i in select value from jsonb_array_elements(coalesce(v_l->'images', '[]'::jsonb)) loop
      -- a drawn symbol (0607) has a kind and no object: it is found by its kind
      -- and its whole footprint (x, y, w, h), so a repeated transfer adds no
      -- second wall and two walls sharing a corner stay two. The trade-off: a
      -- symbol resized in the source arrives as a new one beside the old.
      if v_i->>'kind' is not null then
        update public.plan_images
           set quarter_turns = coalesce((v_i->>'quarter_turns')::smallint, 0)
         where level_id = v_lid and kind = v_i->>'kind'
           and x = (v_i->>'x')::int and y = (v_i->>'y')::int
           and w = (v_i->>'w')::int and h = (v_i->>'h')::int;
        if not found then
          insert into public.plan_images (workspace_id, level_id, x, y, w, h, kind, quarter_turns)
          values (p_workspace_id, v_lid, (v_i->>'x')::int, (v_i->>'y')::int, (v_i->>'w')::int, (v_i->>'h')::int,
                  v_i->>'kind', coalesce((v_i->>'quarter_turns')::smallint, 0));
        end if;
        continue;
      end if;
      v_from := v_i->>'storage_path';
      v_to := regexp_replace(v_from, '^[^/]+', p_workspace_id::text);
      if exists (select 1 from public.plan_images where level_id = v_lid and storage_path = v_to) then
        update public.plan_images set x = (v_i->>'x')::int, y = (v_i->>'y')::int, w = (v_i->>'w')::int, h = (v_i->>'h')::int
         where level_id = v_lid and storage_path = v_to;
      else
        insert into public.plan_images (workspace_id, level_id, x, y, w, h, storage_path)
        values (p_workspace_id, v_lid, (v_i->>'x')::int, (v_i->>'y')::int, (v_i->>'w')::int, (v_i->>'h')::int, v_to);
      end if;
      if v_from <> v_to then v_jobs := v_jobs || jsonb_build_object('from', v_from, 'to', v_to); end if;
    end loop;
    -- offices
    for v_o in select value from jsonb_array_elements(coalesce(v_l->'offices', '[]'::jsonb)) loop
      v_name := coalesce(v_o->>'name', '');
      v_area := v_o->>'area_kind';
      if v_area is not null and v_area not in ('workspace', 'parking') then
        raise exception 'unknown area kind %', v_area;
      end if;
      select id, area_kind into v_oid, v_have_area from public.offices where level_id = v_lid
        and (case when v_name <> '' then name = v_name else name = '' and x = (v_o->>'x')::int and y = (v_o->>'y')::int end)
        order by created_at limit 1;
      if v_oid is null then
        insert into public.offices (workspace_id, level_id, name, color, bookable_as_whole, price_cents, area_kind, x, y, w, h)
        values (p_workspace_id, v_lid, v_name, coalesce((v_o->>'color')::int, 0), coalesce((v_o->>'bookable_as_whole')::boolean, false),
                coalesce((v_o->>'price_cents')::int, 0), coalesce(v_area, 'workspace'),
                (v_o->>'x')::int, (v_o->>'y')::int, (v_o->>'w')::int, (v_o->>'h')::int)
        returning id into v_oid;
      else
        if v_area is not null and v_area <> v_have_area then
          raise exception 'the area % cannot become %', v_name, v_area;
        end if;
        update public.offices set color = coalesce((v_o->>'color')::int, color),
          bookable_as_whole = coalesce((v_o->>'bookable_as_whole')::boolean, bookable_as_whole),
          price_cents = coalesce((v_o->>'price_cents')::int, price_cents),
          x = (v_o->>'x')::int, y = (v_o->>'y')::int, w = (v_o->>'w')::int, h = (v_o->>'h')::int
         where id = v_oid;
      end if;
      -- desks
      for v_d in select value from jsonb_array_elements(coalesce(v_o->'desks', '[]'::jsonb)) loop
        v_name := coalesce(v_d->>'name', '');
        select id into v_did from public.desks where office_id = v_oid
          and (case when v_name <> '' then name = v_name else name = '' and x = (v_d->>'x')::int and y = (v_d->>'y')::int end)
          order by created_at limit 1;
        if v_did is null then
          insert into public.desks (workspace_id, office_id, name, x, y, w, h, bookable_as_whole, price_cents)
          values (p_workspace_id, v_oid, v_name, (v_d->>'x')::int, (v_d->>'y')::int, (v_d->>'w')::int, (v_d->>'h')::int,
                  coalesce((v_d->>'bookable_as_whole')::boolean, false), coalesce((v_d->>'price_cents')::int, 0))
          returning id into v_did;
        else
          update public.desks set x = (v_d->>'x')::int, y = (v_d->>'y')::int, w = (v_d->>'w')::int, h = (v_d->>'h')::int,
            bookable_as_whole = coalesce((v_d->>'bookable_as_whole')::boolean, bookable_as_whole),
            price_cents = coalesce((v_d->>'price_cents')::int, price_cents)
           where id = v_did;
        end if;
        -- seats, rooms and parking slots
        for v_s in select value from jsonb_array_elements(coalesce(v_d->'seats', '[]'::jsonb)) loop
          v_name := coalesce(v_s->>'name', '');
          v_kind := v_s->>'resource_kind';
          if v_kind is not null and v_kind not in ('seat', 'room', 'parking') then
            raise exception 'unknown resource kind %', v_kind;
          end if;
          select id, resource_kind into v_sid, v_have_kind from public.seats where desk_id = v_did
            and (case when v_name <> '' then name = v_name else name = '' and x = (v_s->>'x')::int and y = (v_s->>'y')::int end)
            order by created_at limit 1;
          if v_sid is null then
            insert into public.seats (workspace_id, desk_id, name, x, y, orientation, chair, amenities,
                                      resource_kind, capacity, parking_kind, slot_minutes)
            values (p_workspace_id, v_did, v_name, (v_s->>'x')::int, (v_s->>'y')::int, coalesce(v_s->>'orientation', 'n'),
                    coalesce(v_s->>'chair', ''), public.jsonb_text_array(v_s->'amenities'),
                    coalesce(v_kind, 'seat'), (v_s->>'capacity')::int, v_s->>'parking_kind',
                    (v_s->>'slot_minutes')::int)
            returning id into v_sid;
          else
            if v_kind is not null and v_kind <> v_have_kind then
              raise exception 'the slot % is a % here and cannot become a %', v_name, v_have_kind, v_kind;
            end if;
            update public.seats set x = (v_s->>'x')::int, y = (v_s->>'y')::int, orientation = coalesce(v_s->>'orientation', orientation),
              chair = coalesce(v_s->>'chair', chair),
              amenities = public.jsonb_text_array(v_s->'amenities'),
              capacity = case when v_s ? 'capacity' then (v_s->>'capacity')::int else capacity end,
              parking_kind = case when v_s ? 'parking_kind' then v_s->>'parking_kind' else parking_kind end,
              slot_minutes = case when v_s ? 'slot_minutes' then (v_s->>'slot_minutes')::int else slot_minutes end
             where id = v_sid;
          end if;
          -- accessories by name: the source's set becomes the seat's set
          delete from public.seat_accessories where seat_id = v_sid;
          for v_acc in select jsonb_array_elements_text(coalesce(v_s->'accessories', '[]'::jsonb)) loop
            select id into v_aid from public.accessories where workspace_id = p_workspace_id and name = v_acc limit 1;
            if v_aid is not null then
              insert into public.seat_accessories (workspace_id, seat_id, accessory_id) values (p_workspace_id, v_sid, v_aid)
              on conflict do nothing;
            end if;
          end loop;
          -- its charging station: one per EV slot, upserted on the slot
          v_st := v_s->'station';
          if v_st is not null and jsonb_typeof(v_st) = 'object' then
            v_aid := null;
            if coalesce(v_st->>'accessory', '') <> '' then
              select id into v_aid from public.accessories
               where workspace_id = p_workspace_id and name = v_st->>'accessory' limit 1;
              if v_aid is null then
                raise exception 'the charging station of % names the accessory %, which this space does not have',
                  v_name, v_st->>'accessory';
              end if;
            end if;
            insert into public.charging_stations (workspace_id, seat_id, name, connector, power_kw, accessory_id, active)
            values (p_workspace_id, v_sid, coalesce(v_st->>'name', ''), v_st->>'connector',
                    (v_st->>'power_kw')::numeric, v_aid, coalesce((v_st->>'active')::boolean, true))
            on conflict (seat_id) do update
              set name = excluded.name, connector = excluded.connector, power_kw = excluded.power_kw,
                  accessory_id = excluded.accessory_id, active = excluded.active;
          end if;
        end loop;
      end loop;
    end loop;
  end loop;
  return jsonb_build_object('copy_jobs', v_jobs);
end;
$function$
