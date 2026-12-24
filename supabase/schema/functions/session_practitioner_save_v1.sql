-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_practitioner_save_v1(p_workspace_id uuid, p_id uuid, p_display_name text, p_public_lines text, p_service_ids uuid[], p_hours jsonb, p_expected_revision integer DEFAULT NULL::integer, p_engagements jsonb DEFAULT NULL::jsonb, p_travel_minutes integer DEFAULT NULL::integer)
 RETURNS uuid
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  v_id uuid;
  v_item jsonb;
  v_engagement uuid;
begin
  if public.mcp_is_delegated() then
    raise exception 'an assistant does not save a practitioner' using errcode = 'DKN01';
  end if;
  if not public.has_permission(p_workspace_id, 'manageServices') then
    raise exception 'only whoever manages the services saves a practitioner' using errcode = 'DKN01';
  end if;
  if p_hours is not null and jsonb_typeof(p_hours) <> 'array' then
    raise exception 'the hours are a list' using errcode = 'DKO01', detail = 'hours_shape';
  end if;
  if p_engagements is not null and jsonb_typeof(p_engagements) <> 'array' then
    raise exception 'the engagements are a list' using errcode = 'DKO01', detail = 'engagements_shape';
  end if;
  if p_id is null then
    insert into public.session_practitioners (workspace_id, display_name, public_lines)
    values (p_workspace_id, btrim(p_display_name), btrim(coalesce(p_public_lines, '')))
    returning id into v_id;
  else
    update public.session_practitioners
       set display_name = btrim(p_display_name), public_lines = btrim(coalesce(p_public_lines, ''))
     where id = p_id and workspace_id = p_workspace_id
       and (p_expected_revision is null or revision = p_expected_revision)
    returning id into v_id;
    -- #4801: written over the revision read only; another manager's change since is never overwritten
    if v_id is null and p_expected_revision is not null
       and exists (select 1 from public.session_practitioners where id = p_id and workspace_id = p_workspace_id) then
      raise exception 'the practitioner changed since it was read' using errcode = 'DKO05', detail = 'practitioner_changed';
    end if;
    if v_id is null then
      raise exception 'not a practitioner of this business' using errcode = 'DKO01', detail = 'practitioner_unknown';
    end if;
  end if;
  -- an app that does not know the minutes sends none and leaves them; no minutes is no row. The practitioner's own row is
  -- written above in every case, so its revision moves on for a change of the minutes alone too
  if p_travel_minutes = 0 then
    delete from public.session_practitioner_travel where workspace_id = p_workspace_id and practitioner_id = v_id;
  elsif p_travel_minutes is not null then
    insert into public.session_practitioner_travel (practitioner_id, workspace_id, minutes)
    values (v_id, p_workspace_id, p_travel_minutes)
    on conflict (practitioner_id) do update set minutes = excluded.minutes;
  end if;
  -- the services and the week are written whole: what the sheet holds is what the practitioner keeps
  delete from public.session_practitioner_services where workspace_id = p_workspace_id and practitioner_id = v_id;
  insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id)
  select p_workspace_id, v_id, s from unnest(coalesce(p_service_ids, '{}'::uuid[])) as s;
  delete from public.session_practitioner_hours where workspace_id = p_workspace_id and practitioner_id = v_id;
  insert into public.session_practitioner_hours (workspace_id, practitioner_id, weekday, on_date, starts, ends, available)
  select p_workspace_id, v_id, (h ->> 'weekday')::int, (h ->> 'on_date')::date, (h ->> 'starts')::time,
         (h ->> 'ends')::time, coalesce((h ->> 'available')::boolean, true)
    from jsonb_array_elements(coalesce(p_hours, '[]'::jsonb)) as h;
  -- #4352: the engagements are not written whole: those named by id are ended (first, so one ended on a day and the next
  -- begun that day never meet), the others are added, and an engagement the list does not name is kept as it is
  for v_item in select e from jsonb_array_elements(coalesce(p_engagements, '[]'::jsonb)) as e where e ? 'id' loop
    update public.session_practitioner_engagements
       set valid_until = (v_item ->> 'valid_until')::date
     where id = (v_item ->> 'id')::uuid and practitioner_id = v_id and workspace_id = p_workspace_id;
    if not found then
      raise exception 'not an engagement of this practitioner' using errcode = 'DKO01', detail = 'engagement_unknown';
    end if;
  end loop;
  for v_item in select e from jsonb_array_elements(coalesce(p_engagements, '[]'::jsonb)) as e where not e ? 'id' loop
    insert into public.session_practitioner_engagements (workspace_id, practitioner_id, kind, valid_from, valid_until)
    values (p_workspace_id, v_id, v_item ->> 'kind', (v_item ->> 'valid_from')::date, (v_item ->> 'valid_until')::date)
    returning id into v_engagement;
    if v_item ->> 'member_id' is not null then
      insert into public.session_practitioner_engagement_members (engagement_id, workspace_id, member_id)
      values (v_engagement, p_workspace_id, (v_item ->> 'member_id')::uuid);
    end if;
    if v_item ->> 'supplier_id' is not null then
      insert into public.session_practitioner_engagement_suppliers (engagement_id, workspace_id, supplier_id)
      values (v_engagement, p_workspace_id, (v_item ->> 'supplier_id')::uuid);
    end if;
    -- said now, not when the transaction ends: an employee names a member, a contractor or a supplied practitioner a supplier
    if (v_item ->> 'kind' = 'employee' and v_item ->> 'member_id' is null)
       or (v_item ->> 'kind' in ('contractor', 'supplied') and v_item ->> 'supplier_id' is null) then
      raise exception 'an employee is linked to a member, a contractor or a supplied practitioner to a supplier'
        using errcode = 'DKO01', detail = 'engagement_link';
    end if;
    -- the services it covers, among those the practitioner gives (written above); none named covers them all
    if jsonb_typeof(v_item -> 'service_ids') = 'array' then
      if exists (select 1 from jsonb_array_elements_text(v_item -> 'service_ids') as s
                  where not exists (select 1 from public.session_practitioner_services ps
                                     where ps.practitioner_id = v_id and ps.service_id = s::uuid)) then
        raise exception 'the practitioner gives this service' using errcode = 'DKO01', detail = 'practitioner_service';
      end if;
      insert into public.session_practitioner_engagement_services (engagement_id, workspace_id, service_id)
      select distinct v_engagement, p_workspace_id, s::uuid from jsonb_array_elements_text(v_item -> 'service_ids') as s;
    end if;
  end loop;
  return v_id;
end;
$function$
