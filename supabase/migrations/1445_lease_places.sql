-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (a new key in what a lease answers and one it may be saved with; an app of the last release sends no places, and the
-- places of a lease stay as they are)
--
-- What a lease of the business covers: its sites, floors, rooms, tables and seats, each for a period.
--
--   * lease_places holds one row per place and period. covered_to may be empty: until the lease ends.
--   * save_premises_lease_v1 takes places, a list of {kind, id, from, to} that replaces what the lease covers. Without the key
--     the places stay. covered_levels is kept as it is written.
--   * No place is covered twice at the same time: not by one lease, and not by two running ones (active, or under notice until
--     the day it ends). A place counts with all it is part of and all that is part of it. A draft blocks nobody; it is checked
--     when it is saved and again when its first term makes it active.
--   * A draft keeps the first amount that was typed and how often it is paid (first_amount_cents, first_every_months), so that
--     nothing is lost before the lease runs. The first term says both from then on, and they are cleared.
--   * Existing leases get no places here: a site and a written level do not say which rooms are meant.
--
-- Refusals, all DKG11 {field, reason, ...}: places malformed; places[n].kind unknown; places[n].id malformed or unknown (not of
-- this business, or not there); places[n].from malformed or before_start; places[n].to malformed or before_from; places twice or
-- part_of {place, other}; places covered {place, other, lease, from, to}; first_amount_cents and first_every_months out_of_range
-- or not_draft.
--
-- The functions that write a lease hold the lock of the business before they read; no booking is locked. A place that is moved
-- on the plan or deleted from it does not change a lease.

-- a definition with one passage replaced; null when the passage is not there exactly once
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text language sql as $fn$
  select case when (length(p_def) - length(replace(p_def, p_old, ''))) = length(p_old) then replace(p_def, p_old, p_new) end
$fn$;

-- place_id names a row of the plan without a foreign key: a place that is deleted stays part of what the lease covered
create table public.lease_places (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null,
  lease_id uuid not null,
  kind text not null check (kind in ('site', 'level', 'office', 'desk', 'seat')),
  place_id uuid not null,
  covered_from date not null,
  covered_to date,
  created_by uuid references public.members(id),
  foreign key (workspace_id, lease_id) references public.premises_leases (workspace_id, id) on delete cascade,
  check (covered_to is null or covered_to >= covered_from)
);
select public.ensure_system_columns('lease_places');
create index lease_places_lease on public.lease_places (lease_id);
select public.ensure_table_guards('public.lease_places', array['viewFinances', 'manageLease'], null);

-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('lease_places', null);
-- END EXPORT TABLE ROWS

-- what a draft was given as its first amount, until its first term says it
alter table public.premises_leases
  -- audience: all row readers
  add column first_amount_cents int check (first_amount_cents > 0),
  add column first_every_months int check (first_every_months in (1, 3, 6, 12));

-- ── where a place is ────────────────────────────────────────────────────────────────────────────────────

-- Where a place of this business is on the plan: the ids and the names from its site down to itself, and a text that sorts places
-- in the order of the plan (rooms, tables and seats as they are read on it, row by row). A floor that says no site belongs to the
-- default site. All three are null for a place the business does not have.
create function public.lease_place_spot(p_workspace_id uuid, p_kind text, p_id uuid, out ids uuid[], out names text[], out spot text[])
language plpgsql stable security definer set search_path = '' as $fn$
declare
  v_kind text := p_kind;
  v_at uuid := p_id;
  v_name text;
  v_rank text;
  v_up uuid;
begin
  while v_at is not null loop
    case v_kind
      when 'seat' then
        select s.name, lpad(s.y::text, 10, '0') || lpad(s.x::text, 10, '0'), s.desk_id into v_name, v_rank, v_up
          from public.seats s where s.id = v_at and s.workspace_id = p_workspace_id;
      when 'desk' then
        select d.name, lpad(d.y::text, 10, '0') || lpad(d.x::text, 10, '0'), d.office_id into v_name, v_rank, v_up
          from public.desks d where d.id = v_at and d.workspace_id = p_workspace_id;
      when 'office' then
        select o.name, lpad(o.y::text, 10, '0') || lpad(o.x::text, 10, '0'), o.level_id into v_name, v_rank, v_up
          from public.offices o where o.id = v_at and o.workspace_id = p_workspace_id;
      when 'level' then
        -- a sort order may be negative
        select l.name, lpad((l.sort_order + 2147483648)::text, 10, '0'), coalesce(l.site_id, (public.default_site(p_workspace_id)).id)
          into v_name, v_rank, v_up from public.levels l where l.id = v_at and l.workspace_id = p_workspace_id;
      when 'site' then
        select s.name, case when s.is_default then '0' else '1' end || lpad((s.sort_order + 2147483648)::text, 10, '0') || s.name, null
          into v_name, v_rank, v_up from public.sites s where s.id = v_at and s.workspace_id = p_workspace_id;
      else
        return;
    end case;
    if v_name is null then return; end if;
    ids := v_at || ids;
    names := v_name || names;
    spot := (v_rank || v_at::text) || spot;
    v_at := v_up;
    v_kind := case v_kind when 'seat' then 'desk' when 'desk' then 'office' when 'office' then 'level' else 'site' end;
  end loop;
end;
$fn$;
revoke execute on function public.lease_place_spot(p_workspace_id uuid, p_kind text, p_id uuid, out ids uuid[], out names text[], out spot text[]) from public, anon, authenticated;

-- What a lease covers, in the order of the plan. A place that was deleted since comes last, with its id and without a name.
create function public.lease_places_json(p_lease_id uuid)
returns jsonb language sql stable security definer set search_path = '' as $fn$
  select coalesce(jsonb_agg(jsonb_build_object('kind', p.kind, 'id', p.place_id, 'name', x.names[cardinality(x.names)],
      'path', coalesce(to_jsonb(x.names), '[]'), 'from', p.covered_from, 'to', p.covered_to)
      order by x.spot collate "C" nulls last, p.place_id, p.covered_from), '[]')
    from public.lease_places p cross join lateral public.lease_place_spot(p.workspace_id, p.kind, p.place_id) x
   where p.lease_id = p_lease_id;
$fn$;
revoke execute on function public.lease_places_json(uuid) from public, anon, authenticated;

-- ── no place is covered twice ───────────────────────────────────────────────────────────────────────────

-- Refuses a lease that covers a place twice at one time, or one a running lease covers: the place itself, what it is part of or
-- what is part of it. Both the first and the last day of a period are covered. A running lease covers nothing after the day it
-- ends; its fixed term does not end it. The caller holds the lock of the business.
create function public.lease_places_check(p_lease public.premises_leases)
returns void language plpgsql stable security definer set search_path = '' as $fn$
declare
  c record;
  v_place text;
  v_other text;
begin
  with covered as (
    select p.id, p.lease_id, p.kind, p.place_id, p.covered_from, least(p.covered_to, l.effective_end) as covered_end,
           coalesce(x.ids, array[p.place_id]) as ids, x.names, x.spot, l.premises, l.supplier_id
      from public.premises_leases l
      join public.lease_places p on p.lease_id = l.id
      cross join lateral public.lease_place_spot(p.workspace_id, p.kind, p.place_id) x
     where l.workspace_id = p_lease.workspace_id and (l.id = p_lease.id or l.status in ('active', 'notice_given'))
       -- a place from after the day its lease ends is never covered
       and p.covered_from <= coalesce(least(p.covered_to, l.effective_end), 'infinity')
  )
  select a.lease_id = b.lease_id as own, a.place_id = b.place_id as same, b.place_id = any(a.ids) as inside,
         coalesce(nullif(a.names[cardinality(a.names)], ''), a.kind) as place_name,
         coalesce(nullif(b.names[cardinality(b.names)], ''), b.kind) as other_name,
         jsonb_build_object('kind', a.kind, 'id', a.place_id, 'name', a.names[cardinality(a.names)], 'path', coalesce(to_jsonb(a.names), '[]')) as place,
         jsonb_build_object('kind', b.kind, 'id', b.place_id, 'name', b.names[cardinality(b.names)], 'path', coalesce(to_jsonb(b.names), '[]')) as other,
         b.lease_id, b.premises, s.name as supplier_name,
         greatest(a.covered_from, b.covered_from) as both_from, least(a.covered_end, b.covered_end) as both_to
    into c
    from covered a
    join covered b on b.id <> a.id and a.covered_from <= coalesce(b.covered_end, 'infinity') and b.covered_from <= coalesce(a.covered_end, 'infinity')
     -- within the lease the inner place is named first; the place of another lease may be on either side
     and (b.place_id = any(a.ids) or (b.lease_id <> a.lease_id and a.place_id = any(b.ids)))
    left join public.suppliers s on s.id = b.supplier_id
   where a.lease_id = p_lease.id
   order by a.lease_id <> b.lease_id, a.spot collate "C", b.spot collate "C", a.covered_from, b.covered_from
   limit 1;
  if not found then return; end if;

  if c.own then
    perform public.refuse('DKG11', jsonb_build_object('field', 'places', 'reason', case when c.same then 'twice' else 'part_of' end,
        'place', c.place, 'other', c.other),
      case when c.same then format('%s is named twice for the same time', c.place_name) else format('%s is part of %s', c.place_name, c.other_name) end);
  end if;
  perform public.refuse('DKG11', jsonb_build_object('field', 'places', 'reason', 'covered', 'place', c.place, 'other', c.other,
      'lease', jsonb_build_object('id', c.lease_id, 'premises', c.premises, 'supplier_name', c.supplier_name), 'from', c.both_from, 'to', c.both_to),
    case when c.same then format('%s is already covered by the lease "%s"', c.place_name, c.premises)
         when c.inside then format('%s is part of %s, which the lease "%s" covers already', c.place_name, c.other_name, c.premises)
         else format('%s is part of %s, and the lease "%s" covers it already', c.other_name, c.place_name, c.premises) end);
end;
$fn$;
revoke execute on function public.lease_places_check(public.premises_leases) from public, anon, authenticated;

-- ── saving them ─────────────────────────────────────────────────────────────────────────────────────────

-- Writes what a lease that was just saved covers, and checks it. The places of p_payload replace the ones it had; without the
-- key they stay, but what was covered from the first day of the lease (p_start, before it was saved) follows when that day moves.
create function public.lease_places_save(p_lease public.premises_leases, p_payload jsonb, p_start date, p_member uuid)
returns void language plpgsql security definer set search_path = '' as $fn$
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
$fn$;
revoke execute on function public.lease_places_save(public.premises_leases, jsonb, date, uuid) from public, anon, authenticated;

-- Keeps the first amount of a draft and how often it is paid, as p_payload gives them, and answers the lease with them. A key
-- that is not there leaves its value; null or an empty text clears it. A lease that runs has its terms and takes neither.
create function public.lease_first_amount_save(p_lease public.premises_leases, p_payload jsonb)
returns public.premises_leases language plpgsql security definer set search_path = '' as $fn$
declare
  l public.premises_leases := p_lease;
  v_key text;
  v_value int;
begin
  foreach v_key in array array['first_amount_cents', 'first_every_months'] loop
    continue when not p_payload ? v_key;
    if l.status <> 'draft' then
      perform public.refuse('DKG11', jsonb_build_object('field', v_key, 'reason', 'not_draft'), 'a lease that runs has its amounts as terms');
    end if;
    if coalesce(p_payload ->> v_key, '') <> '' and not pg_input_is_valid(p_payload ->> v_key, 'integer') then
      perform public.refuse('DKG11', jsonb_build_object('field', v_key, 'reason', 'out_of_range'), 'the first amount is a whole number of cents, paid every 1, 3, 6 or 12 months');
    end if;
    v_value := nullif(p_payload ->> v_key, '')::int;
    if v_key = 'first_amount_cents' then
      if v_value <= 0 then
        perform public.refuse('DKG11', jsonb_build_object('field', v_key, 'reason', 'out_of_range'), 'the amount must be positive');
      end if;
      l.first_amount_cents := v_value;
    else
      if v_value not in (1, 3, 6, 12) then
        perform public.refuse('DKG11', jsonb_build_object('field', v_key, 'reason', 'out_of_range'), 'a term is paid every 1, 3, 6 or 12 months');
      end if;
      l.first_every_months := v_value;
    end if;
  end loop;
  if row(l.first_amount_cents, l.first_every_months) is distinct from row(p_lease.first_amount_cents, p_lease.first_every_months) then
    update public.premises_leases x set first_amount_cents = l.first_amount_cents, first_every_months = l.first_every_months
     where x.id = l.id returning x.* into l;
  end if;
  return l;
end;
$fn$;
revoke execute on function public.lease_first_amount_save(public.premises_leases, jsonb) from public, anon, authenticated;

-- a lease is saved with its places and its first amount, and answers them
do $patch$
declare
  v_def text;
begin
  v_def := pg_get_functiondef('public.save_premises_lease_v1(uuid, uuid, integer, jsonb, uuid)'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def, '  v_result jsonb;', '  v_result jsonb;
  v_start date; -- the start of the lease before this change');
  v_def := pg_temp.anchor_replace(v_def, '    if l.status in (''notice_given'', ''ended'') then', '    v_start := l.starts_on;
    if l.status in (''notice_given'', ''ended'') then');
  v_def := pg_temp.anchor_replace(v_def, '  v_result := public.premises_lease_json(l);',
    '  l := public.lease_first_amount_save(l, p_payload);
  perform public.lease_places_save(l, p_payload, v_start, v_me);
  v_result := public.premises_lease_json(l);');
  if v_def is null then raise exception '1445: save_premises_lease_v1 anchor missing' using errcode = 'P0001'; end if;
  execute v_def;

  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.premises_lease_json(public.premises_leases)'::regprocedure),
    '    ''covered_levels'', l.covered_levels,', '    ''covered_levels'', l.covered_levels, ''places'', public.lease_places_json(l.id),
    ''first_amount_cents'', l.first_amount_cents, ''first_every_months'', l.first_every_months,');
  if v_def is null then raise exception '1445: premises_lease_json anchor missing' using errcode = 'P0001'; end if;
  execute v_def;
end;
$patch$;

-- A new amount of a lease; the first one makes a draft active, so its places are checked again. The body is that of the database
-- before this file, with the changes of 0506 and 1365; its refusals keep their words and carry a code now.
-- restates 0474: 15 of 107 lines change
CREATE OR REPLACE FUNCTION public.add_lease_term_v1(p_workspace_id uuid, p_lease_id uuid, p_revision integer, p_kind text, p_label text, p_amount_cents integer, p_every_months integer, p_effective_from date, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  l public.premises_leases;
  v_prev public.lease_terms;
  v_name text;
  v_title text;
  v_label text := btrim(coalesce(p_label, ''));
  v_schedule uuid;
  v_result jsonb;
  v_applier uuid := public.lease_apply_actor(p_workspace_id);
  v_apply boolean := v_applier is not null;
  v_event uuid;
begin
  if auth.uid() is null then perform public.refuse('DKN01', null, 'not signed in'); end if;
  -- Applying a confirmed change acts as the member who asked for it.
  if v_apply then
    v_me := v_applier;
  else
    v_me := public.lease_actor(p_workspace_id, true);
  end if;
  v_digest := md5(v_me::text || p_lease_id::text || coalesce(p_revision, 0)::text || coalesce(p_kind, '')
                  || v_label || coalesce(p_amount_cents, 0)::text || coalesce(p_every_months, 1)::text
                  || coalesce(p_effective_from::text, ''));
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'lease_term', v_digest);
  if v_done is not null then return v_done; end if;
  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));

  select * into l from public.premises_leases
   where id = p_lease_id and workspace_id = p_workspace_id for update;
  if l.id is null then perform public.refuse('DKG11', '{"field": "lease", "reason": "unknown"}'::jsonb, 'unknown lease'); end if;
  if l.revision <> coalesce(p_revision, 0) then raise exception 'stale revision' using errcode = 'DK409', detail = jsonb_build_object('revision', l.revision)::text; end if;
  if l.status in ('notice_given', 'ended') then
    perform public.refuse('DKG11', '{"field": "lease", "reason": "terminated"}'::jsonb, 'a lease that has been terminated takes no new term');
  end if;
  if p_kind not in ('rent', 'service_charge_advance', 'other') then perform public.refuse('DKG11', '{"field": "kind", "reason": "unknown"}'::jsonb, 'unknown term kind'); end if;
  if p_kind = 'other' and v_label = '' then perform public.refuse('DKG11', '{"field": "label", "reason": "missing"}'::jsonb, 'name the other charge'); end if;
  if p_kind <> 'other' then v_label := ''; end if;
  if coalesce(p_amount_cents, 0) <= 0 then perform public.refuse('DKG11', '{"field": "amount_cents", "reason": "out_of_range"}'::jsonb, 'the amount must be positive'); end if;
  if coalesce(p_every_months, 1) not in (1, 3, 6, 12) then perform public.refuse('DKG11', '{"field": "every_months", "reason": "out_of_range"}'::jsonb, 'a term is paid every 1, 3, 6 or 12 months'); end if;
  if p_effective_from is null or p_effective_from < l.starts_on then
    perform public.refuse('DKG11', '{"field": "effective_from", "reason": "before_start"}'::jsonb, 'a term cannot start before the lease');
  end if;
  -- the first term makes a draft active, and from then on it covers its places
  if l.status = 'draft' then perform public.lease_places_check(l); end if;

  select * into v_prev from public.lease_terms t
   where t.lease_id = l.id and t.kind = p_kind and t.label = v_label and t.effective_to is null
   order by t.effective_from desc limit 1 for update;
  if v_prev.id is not null then
    if p_effective_from <= v_prev.effective_from then
      perform public.refuse('DKG11', '{"field": "effective_from", "reason": "before_term"}'::jsonb, 'a new term starts after the one in force');
    end if;
    if not v_apply and p_kind = 'rent'
       and public.validation_requires(p_workspace_id, 'lease_change', abs(p_amount_cents - v_prev.amount_cents)) then
      insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
      values (p_workspace_id, 'lease_change', 'submitted', v_me, v_me,
              jsonb_build_object('fn', 'add_term', 'lease_id', l.id, 'premises', l.premises, 'kind', p_kind,
                                 'label', v_label, 'amount_cents', abs(p_amount_cents - v_prev.amount_cents),
                                 'new_amount_cents', p_amount_cents, 'previous_amount_cents', v_prev.amount_cents,
                                 'every_months', coalesce(p_every_months, 1), 'effective_from', p_effective_from),
              'pending')
      returning id into v_event;
      v_result := jsonb_build_object('pending', true, 'event_id', v_event);
      return public.purchase_request_end(p_workspace_id, p_request_id, 'lease_term', v_digest, v_result);
    end if;
    update public.lease_terms set effective_to = p_effective_from - 1 where id = v_prev.id;
    update public.expense_schedules set ends_on = p_effective_from - 1 where id = v_prev.schedule_id;
    perform public.expense_schedule_cut(v_prev.schedule_id, p_effective_from - 1);
  end if;

  select s.name into v_name from public.suppliers s where s.id = l.supplier_id;
  v_title := left(case p_kind when 'rent' then 'Rent' when 'service_charge_advance' then 'Service charges'
                     else v_label end || ' — ' || v_name, 80);
  insert into public.expense_schedules
    (workspace_id, member_id, supplier_id, title, description, amount_cents, starts_on, ends_on,
     unit, every, status, next_due, origin, contract_id)
  values (l.workspace_id, l.responsible_member_id, l.supplier_id, v_title, l.premises, p_amount_cents,
          p_effective_from, null, 'month', coalesce(p_every_months, 1), 'active', p_effective_from,
          'workspace_contract', l.id)
  returning id into v_schedule;
  insert into public.lease_terms
    (workspace_id, lease_id, kind, label, amount_cents, every_months, effective_from, schedule_id, created_by)
  values (l.workspace_id, l.id, p_kind, v_label, p_amount_cents, coalesce(p_every_months, 1),
          p_effective_from, v_schedule, v_me);
  if public.feature_effective(l.workspace_id, 'scheduledExpenses') then
    perform public.expense_schedule_run(v_prev.schedule_id, public.workspace_today(l.workspace_id));
    perform public.expense_schedule_run(v_schedule, public.workspace_today(l.workspace_id));
  end if;
  update public.premises_leases
     set status = case when status = 'draft' then 'active' else status end, revision = revision + 1,
         -- the terms say from now on what the draft kept
         first_amount_cents = null, first_every_months = null
   where id = l.id
  returning * into l;

  v_result := public.premises_lease_json(l);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'lease_term', v_digest, v_result);
end;
$function$;
revoke execute on function public.add_lease_term_v1(uuid, uuid, integer, text, text, integer, integer, date, uuid) from public, anon;

-- Who named a place of a lease stays on it when two records of a person are joined.
insert into public.member_column_decisions (table_name, column_name, decision, new_row_when, reason)
values ('lease_places', 'created_by', 'stays', null, 'says who did it, not whose it is');
select public.member_column_guards_set();

select public.set_deskilo_schema_version(1445);
