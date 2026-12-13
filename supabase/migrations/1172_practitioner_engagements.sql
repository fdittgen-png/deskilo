-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one table with its rules and guards; the practitioner save gains a defaulted engagements parameter; one reader; every
--  existing practitioner gets a "not stated" engagement; nothing stored changes)
--
-- #4352 / #4733 (studio S15, by the owner's clarification of 12 Dec) -- how a practitioner works for the business: dated
-- engagements, several at once. The same person can be the owner, an employee, an independent contractor or supplied by
-- another business, each from one day to another, and two kinds may run at the same time; whether the person is also a
-- member or a customer of the business is another question, not an engagement.
--   * session_practitioner_engagements: one row per engagement -- the practitioner, the kind (owner, employee, contractor,
--     supplied; `unstated` only for a practitioner kept from before), from (inclusive) and until (exclusive; none = it goes
--     on). Two engagements of one kind never overlap for one practitioner; two kinds may. An employee is linked to a member
--     of the same business (its employment record, #3856); a contractor and a supplied practitioner to a supplier of the
--     same business (#3855, whose party links #4690 says which DesKilo business it is). A link to another business's member
--     or supplier is refused in words (DKO01: "This person is not an employee of this business", "This supplier belongs
--     to another business"). An engagement keeps its kind, start and link; it is ended (its until set) and another begins.
--     It is never deleted while its practitioner and its business are there. Linking a supplier needs the purchases on and
--     whoever links it to manage the purchases. Nothing here bills or pays anyone: no self-billing, no payable.
--   * Who writes: whoever manages the services, while the sessions are on (the table guards, assistants denied), through
--     the practitioner's save: session_practitioner_save_v1 gains `p_engagements` (the engagements added, and those ended
--     by id), saved in the same transaction as the practitioner and over the revision it was read at (DKO05 otherwise).
--     A caller that sends none (an older app) saves as before and changes no engagement.
--   * Who reads: session_practitioner_engagements_v1(ws, practitioner) answers whoever reads the practitioners
--     (manageServices) with the word and the dates; the member link too, except to an assistant, which reads the word only;
--     the supplier's name only to whoever manages the purchases; the employment record only to whoever reads the pay
--     (`viewPay`, #3856: until it is in the catalogue, the owners).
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
  member_id uuid,
  supplier_id uuid,
  unique (workspace_id, id),
  foreign key (workspace_id, practitioner_id) references public.session_practitioners (workspace_id, id) on delete cascade,
  foreign key (workspace_id, member_id) references public.members (workspace_id, id) on delete set null (member_id),
  foreign key (workspace_id, supplier_id) references public.suppliers (workspace_id, id) on delete set null (supplier_id),
  -- only a practitioner kept from before has no known start
  constraint session_practitioner_engagements_start check (valid_from is not null or kind = 'unstated'),
  constraint session_practitioner_engagements_dates check (valid_until is null or valid_from is null or valid_from < valid_until),
  -- an employee names a member, a contractor or a supplied practitioner a supplier, the others neither (a link the
  -- member's or the supplier's removal cleared stays cleared: the engagement keeps its kind)
  constraint session_practitioner_engagements_link check (
    case kind
      when 'employee' then supplier_id is null
      when 'contractor' then member_id is null
      when 'supplied' then member_id is null
      else member_id is null and supplier_id is null
    end),
  constraint session_practitioner_engagements_no_overlap exclude using gist
    (practitioner_id with =, kind with =, daterange(valid_from, valid_until, '[)') with &&)
);
select public.ensure_system_columns('session_practitioner_engagements');
create index session_practitioner_engagements_practitioner on public.session_practitioner_engagements (workspace_id, practitioner_id);

create trigger session_practitioner_engagements_rules before insert or update or delete on public.session_practitioner_engagements
  for each row execute function public.session_model_rules();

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
     and ((new.kind, new.valid_from, new.practitioner_id) is distinct from (old.kind, old.valid_from, old.practitioner_id)
          or (new.member_id is distinct from old.member_id and new.member_id is not null)
          or (new.supplier_id is distinct from old.supplier_id and new.supplier_id is not null)) then
    raise exception 'an engagement keeps its kind, start and link: it is ended and another begins'
      using errcode = 'DKO01', detail = 'engagement_fixed';
  end if;
  if new.valid_until is not null and new.valid_from is not null and new.valid_until <= new.valid_from then
    raise exception 'an engagement ends after it starts' using errcode = 'DKO01', detail = 'engagement_dates';
  end if;
  if tg_op = 'INSERT' then
    -- "not stated" is what a practitioner kept from before has; nobody states it
    if new.kind = 'unstated' and auth.uid() is not null then
      raise exception 'an engagement says how the person works' using errcode = 'DKO01', detail = 'engagement_unstated';
    end if;
    if new.kind = 'employee' and new.member_id is null then
      raise exception 'an employee is linked to a member' using errcode = 'DKO01', detail = 'engagement_link';
    end if;
    if new.kind = 'employee'
       and not exists (select 1 from public.members m where m.workspace_id = new.workspace_id and m.id = new.member_id) then
      raise exception 'This person is not an employee of this business' using errcode = 'DKO01', detail = 'member_not_employee';
    end if;
    if new.kind in ('contractor', 'supplied') then
      if new.supplier_id is null then
        raise exception 'a contractor or a supplied practitioner is linked to a supplier'
          using errcode = 'DKO01', detail = 'engagement_link';
      end if;
      if auth.uid() is not null and not (public.feature_effective(new.workspace_id, 'purchases')
                                         and public.has_permission(new.workspace_id, 'managePurchases')) then
        raise exception 'only whoever manages the purchases links a supplier' using errcode = 'DKN01', detail = 'supplier_right';
      end if;
      if not exists (select 1 from public.suppliers s where s.workspace_id = new.workspace_id and s.id = new.supplier_id) then
        raise exception 'This supplier belongs to another business' using errcode = 'DKO01', detail = 'supplier_elsewhere';
      end if;
    end if;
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

select public.ensure_table_guards('public.session_practitioner_engagements', array['manageServices'], array['manageServices']);

-- ── the practitioner's save carries its engagements ─────────────────────
-- restates 1157 with p_engagements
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
  insert into public.session_practitioner_engagements
    (workspace_id, practitioner_id, kind, valid_from, valid_until, member_id, supplier_id)
  select p_workspace_id, v_id, e ->> 'kind', (e ->> 'valid_from')::date, (e ->> 'valid_until')::date,
         (e ->> 'member_id')::uuid, (e ->> 'supplier_id')::uuid
    from jsonb_array_elements(coalesce(p_engagements, '[]'::jsonb)) as e
   where not e ? 'id';
  return v_id;
end;
$fn$;
revoke execute on function public.session_practitioner_save_v1(uuid, uuid, text, text, uuid[], jsonb, int, jsonb) from public, anon;
grant execute on function public.session_practitioner_save_v1(uuid, uuid, text, text, uuid[], jsonb, int, jsonb) to authenticated;

-- ── what a reader reads of them ─────────────────────────────────────────
-- the word and the dates for whoever reads the practitioners; the member link except to an assistant; the supplier's name
-- with the purchases right; the employment record with the pay right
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
             || case when v_word_only then '{}'::jsonb else jsonb_build_object('member_id', e.member_id) end
             || case when v_suppliers and e.supplier_id is not null then jsonb_build_object(
                  'supplier_id', e.supplier_id,
                  'supplier_name', (select s.name from public.suppliers s where s.workspace_id = e.workspace_id and s.id = e.supplier_id))
                else '{}'::jsonb end
             || case when v_pay and e.kind = 'employee' then jsonb_build_object('employment', jsonb_build_object(
                  'employed', coalesce((select me.employed from public.member_employment me where me.member_id = e.member_id), false)))
                else '{}'::jsonb end
             order by e.practitioner_id, e.valid_from nulls first, e.kind)
      from public.session_practitioner_engagements e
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
('session_practitioner_engagements', 'manageServices');
-- END EXPORT TABLE ROWS

select public.set_deskilo_schema_version(1172);
