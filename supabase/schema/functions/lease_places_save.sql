-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.lease_places_save(p_lease premises_leases, p_payload jsonb, p_start date, p_member uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_places jsonb;
  v_had text[];
  v_place jsonb;
  v_n bigint;
  v_field text;
  v_id uuid;
  v_name text;
  v_key text;
  v_from date;
  v_to date;
begin
  if p_payload ? 'places' then
    v_places := p_payload -> 'places';
    if jsonb_typeof(v_places) is distinct from 'array' then
      perform public.refuse('DKG11', '{"field": "places", "reason": "malformed"}'::jsonb, 'the places of a lease are a list');
    end if;
  else
    if p_start is not distinct from p_lease.starts_on then return; end if;
    select jsonb_agg(case when x.e ->> 'from' = p_start::text then x.e - 'from' else x.e end order by x.i) into v_places
      from jsonb_array_elements(public.lease_places_json(p_lease.id)) with ordinality x(e, i);
    if v_places is null then return; end if;
  end if;

  select array_agg(p.kind || p.place_id) into v_had from public.lease_places p where p.lease_id = p_lease.id;
  delete from public.lease_places p where p.lease_id = p_lease.id;
  for v_place, v_n in select x.e, x.i - 1 from jsonb_array_elements(v_places) with ordinality x(e, i) order by x.i loop
    v_field := format('places[%s]', v_n);
    if coalesce(v_place ->> 'kind', '') not in ('site', 'level', 'office', 'desk', 'seat') then
      perform public.refuse('DKG11', jsonb_build_object('field', v_field || '.kind', 'reason', 'unknown'), 'a lease covers sites, floors, rooms, tables and seats');
    end if;
    if not coalesce(pg_input_is_valid(v_place ->> 'id', 'uuid'), false) then
      perform public.refuse('DKG11', jsonb_build_object('field', v_field || '.id', 'reason', 'malformed'), 'a place is named by its id');
    end if;
    v_id := (v_place ->> 'id')::uuid;
    select coalesce(nullif(x.names[cardinality(x.names)], ''), v_place ->> 'kind') into v_name
      from public.lease_place_spot(p_lease.workspace_id, v_place ->> 'kind', v_id) x where x.ids is not null;
    if v_name is null then
      -- a place this lease already had may be gone from the plan by now
      if not coalesce((v_place ->> 'kind') || v_id = any(v_had), false) then
        perform public.refuse('DKG11', jsonb_build_object('field', v_field || '.id', 'reason', 'unknown', 'kind', v_place ->> 'kind', 'id', v_id),
          'this place is not one of this business');
      end if;
      v_name := v_place ->> 'kind';
    end if;
    foreach v_key in array array['from', 'to'] loop
      if coalesce(v_place ->> v_key, '') <> '' and not ((v_place ->> v_key) ~ '^\d{4}-\d{2}-\d{2}$' and pg_input_is_valid(v_place ->> v_key, 'date')) then
        perform public.refuse('DKG11', jsonb_build_object('field', v_field || '.' || v_key, 'reason', 'malformed'), 'a day is written YYYY-MM-DD');
      end if;
    end loop;
    v_from := coalesce(nullif(v_place ->> 'from', '')::date, p_lease.starts_on);
    v_to := nullif(v_place ->> 'to', '')::date;
    if v_from < p_lease.starts_on then
      perform public.refuse('DKG11', jsonb_build_object('field', v_field || '.from', 'reason', 'before_start', 'name', v_name, 'starts_on', p_lease.starts_on),
        format('%s cannot be covered before the lease starts', v_name));
    end if;
    if v_to < v_from then
      perform public.refuse('DKG11', jsonb_build_object('field', v_field || '.to', 'reason', 'before_from', 'name', v_name, 'from', v_from),
        format('%s cannot be covered until a day before it begins', v_name));
    end if;
    insert into public.lease_places (workspace_id, lease_id, kind, place_id, covered_from, covered_to, created_by)
    values (p_lease.workspace_id, p_lease.id, v_place ->> 'kind', v_id, v_from, v_to, p_member);
  end loop;
  perform public.lease_places_check(p_lease);
end;
$function$
