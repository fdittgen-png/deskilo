-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- A function may need more than the one function above it: passes are sold on an invoice and taken back with a credit note, a
-- quote goes to a customer on file. The registry names those needs, and a function without one of them is off, on the server as
-- in the app. A business that works with such a function today loses nothing: a need nobody ever chose is switched on, and a
-- need the owner switched off stays off with a mark beside the switches, until the owner has answered.

-- audience: all row readers
alter table public.feature_registry_entries add column also_needs text[];
-- null or named: an empty list would read as "asked and nothing found"; a function that needs itself is never on
alter table public.feature_registry_entries add constraint feature_registry_entries_also_needs
  check (also_needs is null
         or (cardinality(also_needs) > 0 and array_position(also_needs, null) is null and feature_key <> all (also_needs)));
comment on column public.feature_registry_entries.also_needs is
  'The functions this one needs beside its parent: it is off while one of them is off.';

-- BEGIN FEATURE REGISTRY ROWS (dart run tool/build_feature_registry_sql.dart)
insert into public.feature_registry_entries (feature_key, parent, default_on, core, countries, also_needs) values
('sessionPasses', 'sessions', false, false, null, array['invoiceCreditNotes', 'standaloneInvoicing']),
('stockReceiving', 'stockManagement', false, false, null, array['purchaseOrders', 'purchases']),
('customerQuotes', 'standaloneInvoicing', false, false, null, array['billingCustomers']),
('serviceFulfilment', 'billingCustomers', false, false, null, array['standaloneInvoicing']),
('salesOrders', 'billingCustomers', false, false, null, array['standaloneInvoicing']),
('customerItemCodes', 'billingCustomers', false, false, null, array['stockManagement'])
on conflict (feature_key) do update set parent = excluded.parent, default_on = excluded.default_on, core = excluded.core, countries = excluded.countries, also_needs = excluded.also_needs;
-- END FEATURE REGISTRY ROWS

-- Every need is a function of the registry, and nobody waits for itself over parents and needs together.
do $check$
declare
  v_found text;
begin
  select string_agg(e.feature_key || ' -> ' || n.key, ', ') into v_found
    from public.feature_registry_entries e cross join lateral unnest(e.also_needs) n(key)
   where not exists (select 1 from public.feature_registry_entries k where k.feature_key = n.key);
  if v_found is not null then
    raise exception 'needs that are no function of the registry: %', v_found using errcode = 'XX000';
  end if;
  with recursive edge(low, high) as (
    select e.feature_key, n.key
      from public.feature_registry_entries e cross join lateral unnest(array_append(e.also_needs, e.parent)) n(key)
     where n.key is not null
  ), above(low, high) as (
    select low, high from edge
    union
    select a.low, e.high from above a join edge e on e.low = a.high
  )
  select string_agg(low, ', ') into v_found from above where low = high;
  if v_found is not null then
    raise exception 'functions that wait for themselves: %', v_found using errcode = 'XX000';
  end if;
end $check$;

-- The registry as the app's tests and the setup read it, now with the needs of a function that has some.
-- restates 0949
create or replace function public.feature_registry()
returns jsonb language sql stable set search_path to 'public' as $$
  select coalesce(jsonb_object_agg(e.feature_key,
           jsonb_build_object('parent', e.parent, 'default', e.default_on, 'core', e.core)
           || case when e.countries is null then '{}'::jsonb else jsonb_build_object('countries', to_jsonb(e.countries)) end
           || case when e.also_needs is null then '{}'::jsonb else jsonb_build_object('also_needs', to_jsonb(e.also_needs)) end),
         '{}'::jsonb)
    from public.feature_registry_entries e
$$;
revoke execute on function public.feature_registry() from public, anon;
grant execute on function public.feature_registry() to authenticated;

-- Whether a function is on under these switches: its own, its parent's and each need's, and the same for each of those up to
-- the roots. Rights are checked through this for every row a person reads, so it walks up one row at a time and looks at the
-- needs only where there are some. The mark (feature_flags_without_marks) leaves out the needs of its one function, never its
-- parent. A circle is refused: over parents by the length of the one way up, over a need by the number of steps in all.
-- restates 1277
create or replace function public.feature_effective_in(p_flags jsonb, p_key text)
returns boolean language plpgsql stable set search_path to 'public' as $$
declare
  v_parent text;
  v_default boolean;
  v_needs text[];
  v_on boolean;
  v_key text := p_key;
  v_open text[] := '{}';
  v_depth int := 0;
  v_steps int := 0;
begin
  -- no key names no feature: off, like an unknown one
  if p_key is null then
    return false;
  end if;
  loop
    while v_key is not null loop
      select e.parent, e.default_on and e.core, e.also_needs into v_parent, v_default, v_needs
        from public.feature_registry_entries e where e.feature_key = v_key;
      -- An unknown key is off: a gate must never open on a typo. One above it without a row follows what is stored for it.
      if not found and v_steps = 0 then
        return false;
      end if;
      -- the rule of feature_raw, on the row already read
      v_on := case when jsonb_typeof(p_flags -> v_key) = 'boolean' then (p_flags -> v_key)::boolean
                   else coalesce(v_default, false) end;
      if not v_on then
        return false;
      end if;
      if v_needs is not null and (p_flags -> (v_key || 'WithoutNeeds')) is distinct from 'true'::jsonb then
        v_open := v_open || v_needs;
      end if;
      v_key := v_parent;
      v_depth := v_depth + 1;
      v_steps := v_steps + 1;
      if v_depth > 32 or v_steps > 256 then
        raise exception 'feature registry cycle at %', p_key using errcode = 'XX000';
      end if;
    end loop;
    exit when cardinality(v_open) = 0;
    v_key := v_open[1];
    v_open := v_open[2:];
    v_depth := 0;
  end loop;
  return true;
end;
$$;
revoke execute on function public.feature_effective_in(jsonb, text) from public, anon;
grant execute on function public.feature_effective_in(jsonb, text) to authenticated;

-- The switches without the marks. "sessionPassesWithoutNeeds" says of one business that passes go on working although a
-- function they need is off, because the owner switched that one off before the need was known and has not answered yet. It is
-- the state of one business and no function: no file, template, twin or copy carries it.
create or replace function public.feature_flags_without_marks(p_flags jsonb)
returns jsonb language sql immutable set search_path to 'public' as $$
  select case when p_flags is null or jsonb_typeof(p_flags) <> 'object' then p_flags
              else (select coalesce(jsonb_object_agg(e.key, e.value) filter (where e.key !~ 'WithoutNeeds$'), '{}'::jsonb)
                      from jsonb_each(p_flags) e) end
$$;
revoke execute on function public.feature_flags_without_marks(jsonb) from public, anon;
grant execute on function public.feature_flags_without_marks(jsonb) to authenticated, service_role;

-- Every switch of the registry with its value of today, for a file or a saved configuration: without the marks.
-- restates 1277
create or replace function public.resolved_feature_flags(p_flags jsonb)
returns jsonb language sql stable set search_path to 'public' as $$
  with registry as materialized (select public.feature_registry() as features)
  select coalesce(jsonb_object_agg(f.key,
           case when jsonb_typeof(p_flags -> f.key) = 'boolean' then (p_flags -> f.key)::boolean
                else coalesce((f.value ->> 'default')::boolean and (f.value ->> 'core')::boolean, false) end), '{}'::jsonb)
         || coalesce((select jsonb_object_agg(e.key, e.value)
                        from registry r cross join jsonb_each(coalesce(public.feature_flags_without_marks(p_flags), '{}'::jsonb)) e
                       where not r.features ? e.key
                         and jsonb_typeof(e.value) = 'boolean'), '{}'::jsonb)
    from registry r cross join lateral jsonb_each(r.features) f;
$$;
revoke execute on function public.resolved_feature_flags(jsonb) from public, anon;
grant execute on function public.resolved_feature_flags(jsonb) to authenticated;

-- The definition p_def with the one place that matches p_pattern written as p_new; null unless there is exactly one.
-- Installations hold older functions with other line breaks and comments than these files, so a place is named by the
-- words of its code.
create or replace function pg_temp.place_replace(p_def text, p_pattern text, p_new text)
returns text language plpgsql as $f$
begin
  if (select count(*) from regexp_matches(p_def, p_pattern, 'gi')) is distinct from 1 then return null; end if;
  return regexp_replace(p_def, p_pattern, p_new, 'i');
end;
$f$;
revoke execute on function pg_temp.place_replace(text, text, text) from public, anon;

-- imported_feature_flags: a mark in the switches a file or a saved configuration brings is left out.
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.place_replace(pg_get_functiondef('public.imported_feature_flags(jsonb)'::regprocedure),
    'jsonb_each\s*\(\s*p_flags\s*\)', 'jsonb_each(public.feature_flags_without_marks(p_flags))');
  if v_def is null then
    raise exception 'imported_feature_flags does not read the switches where this file expects it' using errcode = 'XX000';
  end if;
  execute v_def;
end $patch$;

-- Keeps the marks of a business through every way its switches are written, so that no way needs to know them: a mark that
-- comes in is dropped, one that was there stays while it is unanswered. Answered means: the function is switched off, or
-- everything it needs is on. Only the step below writes a mark, and it says so with deskilo.feature_marks.
create or replace function public.workspaces_feature_marks()
returns trigger language plpgsql set search_path to 'public' as $$
declare
  v_flags jsonb;
  v_key text;
begin
  if coalesce(current_setting('deskilo.feature_marks', true), '') = 'write' then
    return new;
  end if;
  v_flags := public.feature_flags_without_marks(new.feature_flags);
  if tg_op = 'UPDATE' then
    for v_key in select e.feature_key
                   from jsonb_each(coalesce(old.feature_flags, '{}'::jsonb)) m
                   join public.feature_registry_entries e on e.feature_key || 'WithoutNeeds' = m.key
                  where m.value = 'true'::jsonb
                    and public.feature_raw(v_flags, e.feature_key)
                    and exists (select 1 from unnest(e.also_needs) n(key) where not public.feature_effective_in(v_flags, n.key)) loop
      v_flags := coalesce(v_flags, '{}'::jsonb) || jsonb_build_object(v_key || 'WithoutNeeds', true);
    end loop;
  end if;
  new.feature_flags := v_flags;
  return new;
end;
$$;
revoke execute on function public.workspaces_feature_marks() from public, anon, authenticated;

create trigger workspaces_feature_marks before insert or update of feature_flags on public.workspaces
  for each row execute function public.workspaces_feature_marks();

-- BEGIN UPGRADE 1409_feature_also_needs.sql
-- Every business where a function was on until now and is off with its need, with what is done about it:
--   switched_on  records exist and nobody ever chose what is missing: what is missing is switched on
--   marked       records exist and the owner switched something of it off: everything works on until the owner has answered
--   off          no records: the function is off with its need, and its own switch stays as it is
create or replace function pg_temp.features_without_need()
returns table (workspace_id uuid, feature text, missing text[], outcome text) language sql stable as $f$
  with recursive records(feature, workspace_id) as (
    -- a membership of the space stands in the same table as 'migrated': it is no pass somebody sold or gave
    select 'sessionPasses', r.workspace_id from public.session_entitlements r where r.source_kind <> 'migrated'
    union select 'customerQuotes', r.workspace_id from public.customer_quotes r
    union select 'stockReceiving', r.workspace_id from public.stock_receipt_allocations r
    union select 'salesOrders', r.workspace_id from public.customer_orders r
    union select 'serviceFulfilment', r.workspace_id from public.service_fulfilments r
    union select 'customerItemCodes', r.workspace_id from public.customer_item_codes r
  ), above(feature, key) as (
    select e.feature_key, n.key from public.feature_registry_entries e cross join lateral unnest(e.also_needs) n(key)
    union
    select a.feature, n.key from above a
      join public.feature_registry_entries e on e.feature_key = a.key
      cross join lateral unnest(array_append(e.also_needs, e.parent)) n(key)
     where n.key is not null
  ), waiting as (
    select w.id, k.feature, w.feature_flags as flags,
           (select array_agg(a.key order by a.key collate "C") from above a
             where a.feature = k.feature and not public.feature_raw(w.feature_flags, a.key)) as missing,
           exists (select 1 from records r where r.feature = k.feature and r.workspace_id = w.id) as used
      from public.workspaces w cross join (select e.feature_key as feature from public.feature_registry_entries e where e.also_needs is not null) k
     where public.feature_effective_in(w.feature_flags || jsonb_build_object(k.feature || 'WithoutNeeds', true), k.feature)
       and public.feature_available_in(w.country_code, k.feature)
       and not public.feature_effective_in(w.feature_flags, k.feature)
  )
  select w.id, w.feature, w.missing,
         case when not w.used then 'off'
              when exists (select 1 from unnest(w.missing) m(key) where jsonb_typeof(w.flags -> m.key) = 'boolean') then 'marked'
              else 'switched_on' end
    from waiting w
   order by w.id, w.feature collate "C";
$f$;
revoke execute on function pg_temp.features_without_need() from public, anon;
do $data$
declare
  r record;
begin
  perform set_config('deskilo.feature_marks', 'write', true);
  -- One look at the switches as they were: what one function brings on does not change what is said of the next.
  for r in select * from pg_temp.features_without_need() loop
    raise notice 'business % function %: % (%)', r.workspace_id, r.feature, r.outcome, array_to_string(r.missing, ', ');
    if r.outcome = 'switched_on' then
      update public.workspaces w
         set feature_flags = w.feature_flags || (select jsonb_object_agg(m.key, true) from unnest(r.missing) m(key))
       where w.id = r.workspace_id;
    elsif r.outcome = 'marked' then
      update public.workspaces w
         set feature_flags = w.feature_flags || jsonb_build_object(r.feature || 'WithoutNeeds', true)
       where w.id = r.workspace_id;
    end if;
  end loop;
  perform set_config('deskilo.feature_marks', '', true);
end $data$;
-- END UPGRADE

select public.set_deskilo_schema_version(1409);
