-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (three tables with their rules and guards; the practitioner save gains a defaulted engagements parameter; one reader; the
--  person's own export names the engagements they are linked to; every existing practitioner gets a "not stated"
--  engagement; nothing stored changes)
--
-- #4352 / #4733 (studio S15, by the owner's clarification of 12 Dec) -- how a practitioner works for the business: dated
-- engagements, several at once. The same person can be the owner, an employee, an independent contractor or supplied by
-- another business, each from one day to another, and two kinds may run at the same time; whether the person is also a
-- member or a customer of the business is another question, not an engagement.
--   * session_practitioner_engagements: one row per engagement -- the practitioner, the kind (owner, employee, contractor,
--     supplied; `unstated` only for a practitioner kept from before), from (inclusive) and until (exclusive; none = it goes
--     on). Two engagements of one kind never overlap for one practitioner; two kinds may. An engagement keeps its kind and
--     start; it is ended (its until set) and another begins. It is never deleted while its practitioner and its business
--     are there. Nothing here bills or pays anyone: no self-billing, no payable.
--   * Each link is its own row, read by its own right: session_practitioner_engagement_members links an employee to a
--     member of the same business (its employment record, #3856), read by whoever reads the pay (`viewPay`, #3856: until
--     it is in the catalogue, the owners); session_practitioner_engagement_suppliers links a contractor or a supplied
--     practitioner to a supplier of the same business (#3855, whose party links #4690 say which DesKilo business it is),
--     read and written by whoever manages the purchases, while the purchases are on. A link to another business's member
--     or supplier is refused in words (DKO01: "This person is not an employee of this business", "This supplier belongs
--     to another business"); an employee without a member, or a contractor without a supplier, is refused (DKO01).
--   * Who writes: whoever manages the services, while the sessions are on (the table guards, assistants denied), through
--     the practitioner's save: session_practitioner_save_v1 gains `p_engagements` (the engagements added with their link,
--     and those ended by id), saved in the same transaction as the practitioner and over the revision it was read at
--     (DKO05 otherwise). A caller that sends none (an older app) saves as before and changes no engagement.
--   * Who reads: session_practitioner_engagements_v1(ws, practitioner) answers whoever reads the practitioners
--     (manageServices), an assistant included, with the word and the dates; the supplier (its id and name) only to whoever
--     manages the purchases; the member and the employment record only to whoever reads the pay. The tables answer each
--     reader the same: the links are rows of their own right. The workspace export writes each table under its own right,
--     and a person's own export lists the engagements they are linked to.
--   * Every practitioner kept from before is given one engagement "not stated", with no start and no end: nothing is
--     invented about how they work, and their ids, sessions and bookings stay as they are.
-- An app of the last release saves and reads practitioners as before: the new parameter has a default that changes nothing.

-- ── the engagements ─────────────────────────────────────────────────────
create table public.session_practitioner_engagements (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  practitioner_id uuid not null,
  kind text not null
    constraint session_practitioner_engagements_kind check (kind in ('owner', 'employee', 'contractor', 'supplied', 'unstated')),
  valid_from date,
  valid_until date,
  unique (workspace_id, id),
  foreign key (workspace_id, practitioner_id) references public.session_practitioners (workspace_id, id) on delete cascade,
  -- only a practitioner kept from before has no known start
  constraint session_practitioner_engagements_start check (valid_from is not null or kind = 'unstated'),
  constraint session_practitioner_engagements_dates check (valid_until is null or valid_from is null or valid_from < valid_until),
  constraint session_practitioner_engagements_no_overlap exclude using gist
    (practitioner_id with =, kind with =, daterange(valid_from, valid_until, '[)') with &&)
);
select public.ensure_system_columns('session_practitioner_engagements');
create index session_practitioner_engagements_practitioner on public.session_practitioner_engagements (workspace_id, practitioner_id);

-- an employee's member: read with the pay right
create table public.session_practitioner_engagement_members (
  engagement_id uuid primary key,
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  member_id uuid not null,
  foreign key (workspace_id, engagement_id) references public.session_practitioner_engagements (workspace_id, id) on delete cascade,
  foreign key (workspace_id, member_id) references public.members (workspace_id, id) on delete cascade
);
select public.ensure_system_columns('session_practitioner_engagement_members');
create index session_practitioner_engagement_members_member on public.session_practitioner_engagement_members (member_id);

-- a contractor's or a supplied practitioner's supplier: read with the purchases right
create table public.session_practitioner_engagement_suppliers (
  engagement_id uuid primary key,
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  supplier_id uuid not null,
  foreign key (workspace_id, engagement_id) references public.session_practitioner_engagements (workspace_id, id) on delete cascade,
  foreign key (workspace_id, supplier_id) references public.suppliers (workspace_id, id) on delete cascade
);
select public.ensure_system_columns('session_practitioner_engagement_suppliers');
create index session_practitioner_engagement_suppliers_supplier on public.session_practitioner_engagement_suppliers (supplier_id);

create trigger session_practitioner_engagements_rules before insert or update or delete on public.session_practitioner_engagements
  for each row execute function public.session_model_rules();
create trigger session_practitioner_engagement_members_rules before insert or update or delete
  on public.session_practitioner_engagement_members for each row execute function public.session_model_rules();
create trigger session_practitioner_engagement_suppliers_rules before insert or update or delete
  on public.session_practitioner_engagement_suppliers for each row execute function public.session_model_rules();

-- an engagement's own rules, said in their words before a constraint says them in its own
create or replace function public.session_practitioner_engagements_rule()
returns trigger language plpgsql set search_path = public as $fn$
begin
  if tg_op = 'DELETE' then
    -- ended, never deleted: it goes only with its practitioner or its business
    if auth.uid() is not null
       and exists (select 1 from public.session_practitioners p where p.id = old.practitioner_id)
       and exists (select 1 from public.workspaces w where w.id = old.workspace_id) then
      raise exception 'an engagement is ended, never deleted' using errcode = 'DKO01', detail = 'engagement_kept';
    end if;
    return old;
  end if;
  if tg_op = 'UPDATE'
     and (new.kind, new.valid_from, new.practitioner_id) is distinct from (old.kind, old.valid_from, old.practitioner_id) then
    raise exception 'an engagement keeps its kind and start: it is ended and another begins'
      using errcode = 'DKO01', detail = 'engagement_fixed';
  end if;
  if new.valid_until is not null and new.valid_from is not null and new.valid_until <= new.valid_from then
    raise exception 'an engagement ends after it starts' using errcode = 'DKO01', detail = 'engagement_dates';
  end if;
  -- "not stated" is what a practitioner kept from before has; nobody states it
  if tg_op = 'INSERT' and new.kind = 'unstated' and auth.uid() is not null then
    raise exception 'an engagement says how the person works' using errcode = 'DKO01', detail = 'engagement_unstated';
  end if;
  if exists (select 1 from public.session_practitioner_engagements o
              where o.practitioner_id = new.practitioner_id and o.kind = new.kind and o.id <> new.id
                and daterange(o.valid_from, o.valid_until, '[)') && daterange(new.valid_from, new.valid_until, '[)')) then
    raise exception 'the engagement overlaps another of the same kind' using errcode = 'DKO01', detail = 'engagement_overlap';
  end if;
  return new;
end;
$fn$;
revoke execute on function public.session_practitioner_engagements_rule() from public, anon, authenticated;
create trigger session_practitioner_engagements_rule before insert or update or delete on public.session_practitioner_engagements
  for each row execute function public.session_practitioner_engagements_rule();

-- an employee is linked to a member and a contractor or a supplied practitioner to a supplier: checked when the
-- transaction that adds the engagement ends, whichever door it came through
create or replace function public.session_practitioner_engagements_linked()
returns trigger language plpgsql set search_path = public as $fn$
begin
  if (new.kind = 'employee'
      and not exists (select 1 from public.session_practitioner_engagement_members l where l.engagement_id = new.id))
     or (new.kind in ('contractor', 'supplied')
      and not exists (select 1 from public.session_practitioner_engagement_suppliers l where l.engagement_id = new.id)) then
    raise exception 'an employee is linked to a member, a contractor or a supplied practitioner to a supplier'
      using errcode = 'DKO01', detail = 'engagement_link';
  end if;
  return null;
end;
$fn$;
revoke execute on function public.session_practitioner_engagements_linked() from public, anon, authenticated;
create constraint trigger session_practitioner_engagements_linked after insert on public.session_practitioner_engagements
  deferrable initially deferred for each row execute function public.session_practitioner_engagements_linked();

-- a link names its engagement's own kind and the same business's member or supplier, is never changed, and goes only with
-- its engagement, its member or its supplier
create or replace function public.session_practitioner_engagement_link_rule()
returns trigger language plpgsql set search_path = public as $fn$
declare
  v_member boolean := tg_table_name = 'session_practitioner_engagement_members';
  v_party uuid := case when tg_op = 'DELETE' then null
                       when v_member then (to_jsonb(new) ->> 'member_id')::uuid else (to_jsonb(new) ->> 'supplier_id')::uuid end;
  v_kind text;
begin
  if tg_op = 'DELETE' then
    if auth.uid() is not null
       and exists (select 1 from public.session_practitioner_engagements e where e.id = old.engagement_id)
       and (case when v_member
                 then exists (select 1 from public.members m where m.id = (to_jsonb(old) ->> 'member_id')::uuid)
                 else exists (select 1 from public.suppliers s where s.id = (to_jsonb(old) ->> 'supplier_id')::uuid) end) then
      raise exception 'an engagement''s link goes with it' using errcode = 'DKO01', detail = 'engagement_kept';
    end if;
    return old;
  end if;
  if tg_op = 'UPDATE' then
    raise exception 'an engagement keeps its kind and start: it is ended and another begins'
      using errcode = 'DKO01', detail = 'engagement_fixed';
  end if;
  select e.kind into v_kind from public.session_practitioner_engagements e
   where e.id = new.engagement_id and e.workspace_id = new.workspace_id;
  if v_kind is null or (v_member and v_kind <> 'employee') or (not v_member and v_kind not in ('contractor', 'supplied')) then
    raise exception 'an employee is linked to a member, a contractor or a supplied practitioner to a supplier'
      using errcode = 'DKO01', detail = 'engagement_link';
  end if;
  if v_member then
    if not exists (select 1 from public.members m where m.workspace_id = new.workspace_id and m.id = v_party) then
      raise exception 'This person is not an employee of this business' using errcode = 'DKO01', detail = 'member_not_employee';
    end if;
  else
    if auth.uid() is not null and not (public.feature_effective(new.workspace_id, 'purchases')
                                       and public.has_permission(new.workspace_id, 'managePurchases')) then
      raise exception 'only whoever manages the purchases links a supplier' using errcode = 'DKN01', detail = 'supplier_right';
    end if;
    if not exists (select 1 from public.suppliers s where s.workspace_id = new.workspace_id and s.id = v_party) then
      raise exception 'This supplier belongs to another business' using errcode = 'DKO01', detail = 'supplier_elsewhere';
    end if;
  end if;
  return new;
end;
$fn$;
revoke execute on function public.session_practitioner_engagement_link_rule() from public, anon, authenticated;
create trigger session_practitioner_engagement_members_rule before insert or update or delete
  on public.session_practitioner_engagement_members for each row execute function public.session_practitioner_engagement_link_rule();
create trigger session_practitioner_engagement_suppliers_rule before insert or update or delete
  on public.session_practitioner_engagement_suppliers for each row execute function public.session_practitioner_engagement_link_rule();

select public.ensure_table_guards('public.session_practitioner_engagements', array['manageServices'], array['manageServices']);
select public.ensure_table_guards('public.session_practitioner_engagement_members', array['viewPay'], array['manageServices']);
select public.ensure_table_guards('public.session_practitioner_engagement_suppliers', array['managePurchases'],
                                  array['managePurchases']);

-- ── the practitioner's save carries its engagements ─────────────────────
-- restates 1157: 37 of 92 lines change
drop function if exists public.session_practitioner_save_v1(uuid, uuid, text, text, uuid[], jsonb, int);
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
  end loop;
  return v_id;
end;
$fn$;
revoke execute on function public.session_practitioner_save_v1(uuid, uuid, text, text, uuid[], jsonb, int, jsonb) from public, anon;
grant execute on function public.session_practitioner_save_v1(uuid, uuid, text, text, uuid[], jsonb, int, jsonb) to authenticated;

-- ── what a reader reads of them ─────────────────────────────────────────
-- the word and the dates for whoever reads the practitioners, an assistant included; the supplier with the purchases right;
-- the member and the employment record with the pay right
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
                                'valid_from', e.valid_from, 'valid_until', e.valid_until)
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

-- ── every practitioner kept from before: "not stated" ───────────────────
-- BEGIN UPGRADE 1172_practitioner_engagements.sql
insert into public.session_practitioner_engagements (workspace_id, practitioner_id, kind)
select p.workspace_id, p.id, 'unstated'
  from public.session_practitioners p
 where not exists (select 1 from public.session_practitioner_engagements e where e.practitioner_id = p.id);
-- END UPGRADE

-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('session_practitioner_engagements', 'manageServices'),
('session_practitioner_engagement_members', 'viewPay'),
('session_practitioner_engagement_suppliers', 'managePurchases');
-- END EXPORT TABLE ROWS

-- ── a person's own export: the engagements they are linked to as an employee ──
do $patch$
declare
  v_def text := pg_get_functiondef('public.export_my_data(uuid)'::regprocedure);
  v_old constant text := $a$    'member_employment',(select coalesce(jsonb_agg(to_jsonb(s)),'[]'::jsonb) from public.member_employment s join public.members m on m.id=s.member_id where m.user_id=auth.uid()),
$a$;
  v_new constant text := $a$    'session_practitioner_engagement_members',(select coalesce(jsonb_agg(to_jsonb(l) || jsonb_build_object('kind',e.kind,'valid_from',e.valid_from,'valid_until',e.valid_until)),'[]'::jsonb) from public.session_practitioner_engagement_members l join public.session_practitioner_engagements e on e.id=l.engagement_id join public.members m on m.id=l.member_id where m.user_id=auth.uid()),
$a$;
  v_patched text;
begin
  if (length(v_def) - length(replace(v_def, v_old, ''))) / length(v_old) = 1 then
    v_patched := replace(v_def, v_old, v_old || v_new);
  end if;
  if v_patched is null then
    raise exception 'export_my_data: the anchor of the employment is not there exactly once' using errcode = 'P0001';
  end if;
  execute v_patched;
end;
$patch$;

select public.set_deskilo_schema_version(1172);
