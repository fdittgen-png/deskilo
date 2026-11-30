-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.delete_plan_object(p_kind text, p_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_workspace_id uuid;
  v_enabled boolean;
  v_referenced boolean;
  v_level_ids uuid[] := '{}';
  v_office_ids uuid[] := '{}';
  v_desk_ids uuid[] := '{}';
  v_seat_ids uuid[] := '{}';
begin
  -- Resolve the object and its workspace; owner-only.
  if p_kind = 'seat' then
    select workspace_id into v_workspace_id from public.seats where id = p_id;
  elsif p_kind = 'desk' then
    select workspace_id into v_workspace_id from public.desks where id = p_id;
  elsif p_kind = 'office' then
    select workspace_id into v_workspace_id from public.offices where id = p_id;
  elsif p_kind = 'level' then
    select workspace_id into v_workspace_id from public.levels where id = p_id;
  else
    raise exception 'unknown plan object kind';
  end if;
  if v_workspace_id is null then
    raise exception 'unknown plan object';
  end if;
  if not (public.is_owner_of(v_workspace_id)
          or public.has_permission(v_workspace_id, 'manageSites')) then
    raise exception 'owner only';
  end if;

  -- Server mirror of the client registry default (ON unless the owner
  -- switched it off) — the levelBooking idiom of 0050, inverted default.
  v_enabled := public.feature_effective(v_workspace_id, 'planObjectDelete');

  -- The deleted subtree, root included, per object type — childless
  -- branches stay covered because each list is derived from its parent
  -- list, never from a join through the leaves.
  if p_kind = 'level' then
    v_level_ids := array[p_id];
    select coalesce(array_agg(id), '{}') into v_office_ids
      from public.offices where level_id = p_id;
  elsif p_kind = 'office' then
    v_office_ids := array[p_id];
  end if;
  if p_kind = 'desk' then
    v_desk_ids := array[p_id];
  elsif cardinality(v_office_ids) > 0 then
    select coalesce(array_agg(id), '{}') into v_desk_ids
      from public.desks where office_id = any(v_office_ids);
  end if;
  if p_kind = 'seat' then
    v_seat_ids := array[p_id];
  elsif cardinality(v_desk_ids) > 0 then
    select coalesce(array_agg(id), '{}') into v_seat_ids
      from public.seats where desk_id = any(v_desk_ids);
  end if;

  select exists (
    select 1 from public.reservations r
     where r.seat_id = any(v_seat_ids)
        or r.desk_id = any(v_desk_ids)
        or r.office_id = any(v_office_ids)
        or r.level_id = any(v_level_ids)
  ) into v_referenced;

  if v_referenced and not v_enabled then
    -- Honest degrade: the flag off keeps the historic RESTRICT refusal.
    raise exception 'plan object has reservations';
  end if;

  -- Snapshot + detach. Each reservation's label is ITS OWN target's
  -- chain at delete time, ' · '-separated, up to the target's depth.
  update public.reservations r
     set space_label = w.name || ' · ' || l.name || ' · ' || o.name
                       || ' · ' || d.name || ' · ' || s.name,
         seat_id = null,
         removed_place_hidden = not (l.kind = 'own' and not exists (
             select 1 from public.room_rentals rr where rr.office_id = o.id)),
         status = case when r.status = 'reserved' then 'cancelled'
                       else r.status end
    from public.seats s
    join public.desks d on d.id = s.desk_id
    join public.offices o on o.id = d.office_id
    join public.levels l on l.id = o.level_id
    join public.workspaces w on w.id = s.workspace_id
   where r.seat_id = s.id and s.id = any(v_seat_ids);

  update public.reservations r
     set space_label = w.name || ' · ' || l.name || ' · ' || o.name
                       || ' · ' || d.name,
         desk_id = null,
         removed_place_hidden = not (l.kind = 'own' and not exists (
             select 1 from public.room_rentals rr where rr.office_id = o.id)),
         status = case when r.status = 'reserved' then 'cancelled'
                       else r.status end
    from public.desks d
    join public.offices o on o.id = d.office_id
    join public.levels l on l.id = o.level_id
    join public.workspaces w on w.id = d.workspace_id
   where r.desk_id = d.id and d.id = any(v_desk_ids);

  update public.reservations r
     set space_label = w.name || ' · ' || l.name || ' · ' || o.name,
         office_id = null,
         removed_place_hidden = not (l.kind = 'own' and not exists (
             select 1 from public.room_rentals rr where rr.office_id = o.id)),
         status = case when r.status = 'reserved' then 'cancelled'
                       else r.status end
    from public.offices o
    join public.levels l on l.id = o.level_id
    join public.workspaces w on w.id = o.workspace_id
   where r.office_id = o.id and o.id = any(v_office_ids);

  update public.reservations r
     set space_label = w.name || ' · ' || l.name,
         level_id = null,
         removed_place_hidden = l.kind <> 'own',
         status = case when r.status = 'reserved' then 'cancelled'
                       else r.status end
    from public.levels l
    join public.workspaces w on w.id = l.workspace_id
   where r.level_id = l.id and l.id = any(v_level_ids);

  -- Nothing references the subtree any more — the cascades may run.
  if p_kind = 'seat' then
    delete from public.seats where id = p_id;
  elsif p_kind = 'desk' then
    delete from public.desks where id = p_id;
  elsif p_kind = 'office' then
    delete from public.offices where id = p_id;
  else
    delete from public.levels where id = p_id;
  end if;
end;
$function$
