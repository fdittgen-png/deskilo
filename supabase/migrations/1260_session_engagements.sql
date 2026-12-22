-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one table of the services an engagement covers; a session names the engagement it is given under; one command and one
--  reader; the practitioner's save and the engagements' reader restated with an optional list of services; nothing stored
--  changes)
--
-- Studio S15, the engagements' second part: which services a person gives under which engagement, and the engagement each
-- session is given under.
--   * session_practitioner_engagement_services: the services an engagement covers. An engagement that names none covers
--     every service its practitioner gives, so the engagements kept from before keep covering everything. The same person
--     can be employed for the classes and contracted for the private lessons: two engagements, each naming its services.
--     The services are named when the engagement is added (the practitioner's save, `service_ids` beside the kind) and
--     are among those the practitioner gives; to change them the engagement is ended and another begins that day.
--   * sessions.engagement_id: the engagement a session is given under. Whoever writes the session (the timetable, an
--     appointment, a reassignment), the session takes the one engagement of its practitioner in force on its day that
--     covers its service; "not stated" is taken only when no stated engagement covers it. With two or more, nothing is
--     guessed: the session waits for the person assigning to choose. A session moved to another practitioner, service or
--     day takes again the one in force then. A completed session keeps the engagement it had: an engagement ended or
--     changed later leaves the sessions given as they were. The seller of a session is its workspace, always: no seller,
--     payer or venue is stored.
--   * session_engagement_set_v1 chooses one for a session, over the revision it was read at; an engagement ended on that
--     day, of another practitioner or of another business is refused in words (DKO01).
--   * session_engagement_open_v1 lists the sessions still to come that wait for a choice: those with two or more
--     engagements in force and none chosen, those whose engagement has ended by their day (an engagement ended lists its
--     future sessions for reassignment), and those that no engagement covers. Whoever reads the practitioners reads it,
--     an assistant included: it says the engagement's word, never the supplier or the member it names.
-- An app of the last release saves practitioners and reads sessions as before: the new key and the new column are only
-- read by an app that knows them.

-- ── the services an engagement covers ──────────────────────────────────
create table public.session_practitioner_engagement_services (
  engagement_id uuid not null,
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  service_id uuid not null,
  primary key (engagement_id, service_id),
  foreign key (workspace_id, engagement_id) references public.session_practitioner_engagements (workspace_id, id) on delete cascade,
  foreign key (workspace_id, service_id) references public.services (workspace_id, id) on delete cascade
);
select public.ensure_system_columns('session_practitioner_engagement_services');
create index session_practitioner_engagement_services_service
  on public.session_practitioner_engagement_services (workspace_id, service_id);
create trigger session_practitioner_engagement_services_rules before insert or update or delete
  on public.session_practitioner_engagement_services for each row execute function public.session_model_rules();
-- a service offered as a session, as a practitioner's own services are
create trigger session_practitioner_engagement_services_offered before insert or update
  on public.session_practitioner_engagement_services for each row execute function public.session_practitioner_services_rule();
select public.ensure_table_guards('public.session_practitioner_engagement_services', array['manageServices'],
                                  array['manageServices']);

-- ── the engagement a session is given under ────────────────────────────
-- audience: all row readers (which engagement a session is given under is as readable as its practitioner; the word and
-- the links are read through the engagements' own rights)
alter table public.sessions add column if not exists engagement_id uuid;
alter table public.sessions add constraint sessions_engagement
  foreign key (workspace_id, engagement_id) references public.session_practitioner_engagements (workspace_id, id);
create index sessions_engagement on public.sessions (engagement_id) where engagement_id is not null;
-- the stamp trigger rebuilds a row from its compiled form; recompile it now that sessions has a new column
alter function public.system_columns_stamp() cost 100;

-- The engagements of practitioner [p_practitioner_id] in force on [p_day] that cover service [p_service_id]: the stated
-- ones, or, when none is, "not stated".
create or replace function public.session_engagements_in_force(
  p_workspace_id uuid, p_practitioner_id uuid, p_service_id uuid, p_day date)
returns uuid[] language sql stable security definer set search_path = public as $fn$
  with covering as (
    select e.id, e.kind from public.session_practitioner_engagements e
     where e.workspace_id = p_workspace_id and e.practitioner_id = p_practitioner_id
       and daterange(e.valid_from, e.valid_until, '[)') @> p_day
       and (not exists (select 1 from public.session_practitioner_engagement_services x where x.engagement_id = e.id)
            or exists (select 1 from public.session_practitioner_engagement_services x
                        where x.engagement_id = e.id and x.service_id = p_service_id)))
  select coalesce(
    (select array_agg(c.id order by c.id) from covering c where c.kind <> 'unstated'),
    (select array_agg(c.id order by c.id) from covering c where c.kind = 'unstated'),
    '{}'::uuid[])
$fn$;
revoke execute on function public.session_engagements_in_force(uuid, uuid, uuid, date) from public, anon, authenticated;

-- A session takes its engagement whoever writes it: the one chosen, when it is in force and covers it; else the only one
-- in force; else none, and it waits for a choice. A completed session keeps the one it has.
create or replace function public.sessions_engagement()
returns trigger language plpgsql security definer set search_path = public as $fn$
declare
  v_chosen boolean := tg_op = 'INSERT' and new.engagement_id is not null;
  v_in_force uuid[];
begin
  if tg_op = 'UPDATE' then
    if old.state = 'completed' then
      if new.engagement_id is distinct from old.engagement_id then
        raise exception 'a completed session keeps the engagement it was given under'
          using errcode = 'DKO01', detail = 'engagement_frozen';
      end if;
      return new;
    end if;
    v_chosen := new.engagement_id is not null and new.engagement_id is distinct from old.engagement_id;
    -- nothing that decides the engagement changed: no read at all (the timetable rewrites many sessions); a session
    -- completed without one takes the one in force, if there is exactly one, so what it was given under is kept
    if not v_chosen and new.engagement_id is not distinct from old.engagement_id
       and (new.practitioner_id, new.service_id, new.starts_at)
           is not distinct from (old.practitioner_id, old.service_id, old.starts_at)
       and not (new.state = 'completed' and new.engagement_id is null) then
      return new;
    end if;
  end if;
  v_in_force := public.session_engagements_in_force(new.workspace_id, new.practitioner_id, new.service_id,
    (select (new.starts_at at time zone w.timezone)::date from public.workspaces w where w.id = new.workspace_id));
  if v_chosen then
    if not new.engagement_id = any(v_in_force) then
      raise exception 'This engagement has ended or is not this practitioner''s'
        using errcode = 'DKO01', detail = 'engagement_not_in_force';
    end if;
    return new;
  end if;
  if new.engagement_id is null or not new.engagement_id = any(v_in_force) then
    -- exactly one in force is taken without a question; with two or more nothing is guessed
    new.engagement_id := case when cardinality(v_in_force) = 1 then v_in_force[1] end;
  end if;
  return new;
end;
$fn$;
revoke execute on function public.sessions_engagement() from public, anon, authenticated;
create trigger sessions_engagement before insert or update on public.sessions
  for each row execute function public.sessions_engagement();

-- ── choosing a session's engagement ────────────────────────────────────
-- Gives session [p_session_id] engagement [p_engagement_id], over the revision [p_expected_revision] it was read at (none:
-- whatever it is now). Whoever manages the services chooses, as they set the session itself.
create or replace function public.session_engagement_set_v1(
  p_workspace_id uuid, p_session_id uuid, p_engagement_id uuid, p_expected_revision int default null)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_s public.sessions;
begin
  perform public.command_actor(p_workspace_id, 'manageServices', 'sessions',
    'only whoever manages the services chooses a session''s engagement');
  if p_engagement_id is null then
    raise exception 'a session is given under an engagement' using errcode = 'DKO01', detail = 'engagement_not_in_force';
  end if;
  select * into v_s from public.sessions s where s.workspace_id = p_workspace_id and s.id = p_session_id for update;
  if v_s.id is null then
    raise exception 'not a session of this business' using errcode = 'DKO01', detail = 'session_unknown';
  end if;
  if p_expected_revision is not null and v_s.revision <> p_expected_revision then
    raise exception 'the session changed since it was read' using errcode = 'DKO05', detail = 'session_changed';
  end if;
  update public.sessions set engagement_id = p_engagement_id, revision = revision + 1
   where id = v_s.id returning * into v_s;
  return jsonb_build_object('session_id', v_s.id, 'engagement_id', v_s.engagement_id, 'revision', v_s.revision);
end;
$fn$;
revoke execute on function public.session_engagement_set_v1(uuid, uuid, uuid, int) from public, anon;
grant execute on function public.session_engagement_set_v1(uuid, uuid, uuid, int) to authenticated;

-- ── the sessions that wait for a choice ────────────────────────────────
-- The sessions of business [p_workspace_id] still to come whose engagement is to be chosen: none chosen among two or more,
-- one that no longer runs on their day, or none covering them. Each with the engagements it may take, by their word.
create or replace function public.session_engagement_open_v1(p_workspace_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
begin
  if auth.uid() is null or not public.feature_effective(p_workspace_id, 'sessions')
     or not public.has_permission(p_workspace_id, 'manageServices') then
    perform public.refuse('DKN01', null, 'only whoever reads the practitioners reads their sessions'' engagements');
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'session_id', s.id, 'revision', s.revision, 'starts_at', s.starts_at,
             'service_id', s.service_id, 'service_name', sv.name,
             'practitioner_id', s.practitioner_id, 'practitioner_name', p.display_name,
             'engagement_id', s.engagement_id, 'engagement_kind', held.kind,
             'choices', coalesce((select jsonb_agg(jsonb_build_object('id', e.id, 'kind', e.kind, 'valid_from', e.valid_from,
                                                                      'valid_until', e.valid_until) order by e.kind, e.valid_from)
                                    from public.session_practitioner_engagements e where e.id = any(f.in_force)), '[]'::jsonb))
             order by s.starts_at, p.display_name)
      from public.sessions s
      join public.services sv on sv.workspace_id = s.workspace_id and sv.id = s.service_id
      join public.session_practitioners p on p.workspace_id = s.workspace_id and p.id = s.practitioner_id
      join public.workspaces w on w.id = s.workspace_id
      cross join lateral (select public.session_engagements_in_force(s.workspace_id, s.practitioner_id, s.service_id,
                                   (s.starts_at at time zone w.timezone)::date) as in_force) f
      left join public.session_practitioner_engagements held on held.id = s.engagement_id
     where s.workspace_id = p_workspace_id and s.starts_at > now() and s.state in ('draft', 'scheduled', 'held_for_payment')
       -- a practitioner who has stated how they work: one kept from before with "not stated" alone waits for nothing
       and exists (select 1 from public.session_practitioner_engagements st
                    where st.practitioner_id = s.practitioner_id and st.kind <> 'unstated')
       and ((s.engagement_id is null and cardinality(f.in_force) <> 1)
            or (s.engagement_id is not null and not s.engagement_id = any(f.in_force)))), '[]'::jsonb);
end;
$fn$;
revoke execute on function public.session_engagement_open_v1(uuid) from public, anon;
grant execute on function public.session_engagement_open_v1(uuid) to authenticated;

-- ── the practitioner's save: an engagement added names its services ─────
-- restates 1184: 10 of 102 lines change
create or replace function public.session_practitioner_save_v1(
  p_workspace_id uuid,
  p_id uuid,
  p_display_name text,
  p_public_lines text,
  p_service_ids uuid[],
  p_hours jsonb,
  p_expected_revision int default null,
  p_engagements jsonb default null
)
returns uuid
language plpgsql
security invoker
set search_path = public
as $fn$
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
$fn$;
revoke execute on function public.session_practitioner_save_v1(uuid, uuid, text, text, uuid[], jsonb, int, jsonb) from public, anon;
grant execute on function public.session_practitioner_save_v1(uuid, uuid, text, text, uuid[], jsonb, int, jsonb) to authenticated;

-- ── what a reader reads of the engagements: also the services each covers ──
-- restates 1184
create or replace function public.session_practitioner_engagements_v1(p_workspace_id uuid, p_practitioner_id uuid default null)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $fn$
declare
  v_word_only boolean := public.mcp_is_delegated();
  v_suppliers boolean;
  v_pay boolean;
begin
  if auth.uid() is null or not public.has_permission(p_workspace_id, 'manageServices') then
    raise exception 'only whoever reads the practitioners reads their engagements' using errcode = 'DKN01';
  end if;
  v_suppliers := not v_word_only and public.has_permission(p_workspace_id, 'managePurchases');
  v_pay := not v_word_only and public.has_permission(p_workspace_id, 'viewPay');
  return coalesce((
    select jsonb_agg(
             jsonb_build_object('id', e.id, 'practitioner_id', e.practitioner_id, 'kind', e.kind,
                                'valid_from', e.valid_from, 'valid_until', e.valid_until,
                                'service_ids', coalesce((select jsonb_agg(x.service_id order by x.service_id)
                                                           from public.session_practitioner_engagement_services x
                                                          where x.engagement_id = e.id), '[]'::jsonb))
             || case when v_suppliers and l_s.supplier_id is not null then jsonb_build_object(
                  'supplier_id', l_s.supplier_id,
                  'supplier_name', (select s.name from public.suppliers s where s.workspace_id = e.workspace_id and s.id = l_s.supplier_id))
                else '{}'::jsonb end
             || case when v_pay and l_m.member_id is not null then jsonb_build_object('member_id', l_m.member_id,
                  'employment', jsonb_build_object(
                  'employed', coalesce((select me.employed from public.member_employment me where me.member_id = l_m.member_id), false)))
                else '{}'::jsonb end
             order by e.practitioner_id, e.valid_from nulls first, e.kind)
      from public.session_practitioner_engagements e
      left join public.session_practitioner_engagement_members l_m on l_m.engagement_id = e.id
      left join public.session_practitioner_engagement_suppliers l_s on l_s.engagement_id = e.id
     where e.workspace_id = p_workspace_id and (p_practitioner_id is null or e.practitioner_id = p_practitioner_id)), '[]'::jsonb);
end;
$fn$;
revoke execute on function public.session_practitioner_engagements_v1(uuid, uuid) from public, anon;
grant execute on function public.session_practitioner_engagements_v1(uuid, uuid) to authenticated;

-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('session_practitioner_engagement_services', 'manageServices');
-- END EXPORT TABLE ROWS

select public.set_deskilo_schema_version(1260);
