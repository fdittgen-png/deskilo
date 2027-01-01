-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
--
-- A business is made from one's own template, and a VAT rate that comes back is the rate it was.
--
--   * A template brings the answers of the setup it was saved from. create_business_v1 saves the answers of the creation on
--     top of them instead of as the first ones, which the store refused. The app sends an answer to every question and a level
--     for every process, whoever said it: only what the owner said now, and the place in VAT where it was asked, replaces
--     what the template brought; the rest fills what it left open.
--   * set_vat_rates marks as the default the row it wrote for it, never every row of the same name and percentage.
--   * A rate that is added again under its name, percentage and category is the row that is there, in use again, so what
--     points at it is right. Removing and adding it used to leave a row each time: the latest of them was the last in use.
--     A rate that ended is history: going back to its percentage makes a new row.
--   * Two saves of the rates of one business at the same moment come one after the other, so a rate is looked for among the
--     names and percentages that stand.
--   * While a business is made, a rate of its template that was not sent stays in use, because the copied services and
--     packages hold it. Only the default is the one that was sent.
--   * A list of rates that is none, or names no default or two, is refused with DKN02 and what is wrong in the detail.

-- ── the answers ──
create or replace function public.setup_over_template(p_setup jsonb, p_brought public.workspace_setup_journeys, p_vat_asked boolean)
returns jsonb
language plpgsql
immutable
set search_path to 'public'
as $$
declare
  v_setup jsonb := p_setup;
  v_undecided jsonb := coalesce(p_setup -> 'undecided', '[]'::jsonb);
  v_part text;
  v_sent jsonb;
  v_sources jsonb;
  v_there jsonb;
  v_there_sources jsonb;
  v_counts text[];
begin
  foreach v_part in array array['answer', 'level'] loop
    v_sent := coalesce(p_setup -> (v_part || 's'), '{}'::jsonb);
    v_sources := coalesce(p_setup -> (v_part || '_sources'), '{}'::jsonb);
    -- what is no answer goes on as it was sent: the store refuses it by its name
    if jsonb_typeof(v_sent) <> 'object' or jsonb_typeof(v_sources) <> 'object' or jsonb_typeof(v_undecided) <> 'array' then
      return p_setup;
    end if;
    v_there := case v_part when 'answer' then p_brought.answers else p_brought.levels end;
    v_there_sources := case v_part when 'answer' then p_brought.answer_sources else p_brought.level_sources end;
    select coalesce(array_agg(e.key), '{}') into v_counts from jsonb_each(v_sent) e
     where not v_there ? e.key
        or (v_sources ->> e.key = 'owner' and not v_undecided ? e.key)
        or (e.key = 'vat_registered' and p_vat_asked);
    v_setup := v_setup || jsonb_build_object(
      v_part || 's', v_there || (select coalesce(jsonb_object_agg(e.key, e.value), '{}'::jsonb) from jsonb_each(v_sent) e where e.key = any (v_counts)),
      v_part || '_sources', (v_there_sources - v_counts)
        || (select coalesce(jsonb_object_agg(e.key, e.value), '{}'::jsonb) from jsonb_each(v_sources) e where e.key = any (v_counts)));
    if v_part = 'answer' then
      v_setup := v_setup || jsonb_build_object('undecided', (select coalesce(jsonb_agg(q), '[]'::jsonb)
        from jsonb_array_elements_text(v_undecided) q where not v_there ? q or q = any (v_counts)));
    end if;
  end loop;
  return v_setup;
end;
$$;
revoke execute on function public.setup_over_template(jsonb, public.workspace_setup_journeys, boolean) from public, anon, authenticated;
comment on function public.setup_over_template(jsonb, public.workspace_setup_journeys, boolean) is
  'The answers and levels a creation sends, over those its template brought: what the owner said now wins, and the place in VAT where it was asked; the rest fills what the template left open.';

-- the text p_def with p_old replaced by p_new; null unless p_old stands in it exactly once
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text language sql as $fn$
  select case when (length(p_def) - length(replace(p_def, p_old, ''))) = length(p_old) then replace(p_def, p_old, p_new) end
$fn$;

do $do$
declare
  v_def text := pg_get_functiondef('public.create_business_v1(uuid, text, text, text, text, text, boolean, uuid, jsonb, jsonb, jsonb, jsonb)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $o$  v_regime text := p_tax ->> 'regime';$o$, $n$  v_regime text := p_tax ->> 'regime';
  v_brought public.workspace_setup_journeys;
  v_setup jsonb;$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$      perform public.setup_journey_write(v_ws, p_setup -> 'answers', coalesce(p_setup -> 'levels', '{}'::jsonb), null, p_client_request_id,
        p_setup -> 'answer_sources', p_setup -> 'level_sources',
        (select coalesce(array_agg(q), '{}') from jsonb_array_elements_text(coalesce(p_setup -> 'undecided', '[]'::jsonb)) q),
        (p_setup ->> 'catalogue_version')::int);$o$, $n$      -- a template brings answers of its own: the ones sent are saved on top of them, from the version they have
      select j.* into v_brought from public.workspace_setup_journeys j where j.workspace_id = v_ws;
      v_setup := case when found then public.setup_over_template(p_setup, v_brought, p_tax is not null) else p_setup end;
      perform public.setup_journey_write(v_ws, v_setup -> 'answers', coalesce(v_setup -> 'levels', '{}'::jsonb), v_brought.version, p_client_request_id,
        v_setup -> 'answer_sources', v_setup -> 'level_sources',
        (select coalesce(array_agg(q), '{}') from jsonb_array_elements_text(coalesce(v_setup -> 'undecided', '[]'::jsonb)) q),
        (v_setup ->> 'catalogue_version')::int);$n$);
  if v_def is null then raise exception 'create_business_v1 is not the function this was written for' using errcode = 'P0001'; end if;
  execute v_def;
end;
$do$;

-- ── the rates ──
-- restates 0407: 46 of 134 lines change
create or replace function public.set_vat_rates(p_workspace_id uuid, p_rates jsonb)
returns void
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  v_rate jsonb;
  v_defaults int := 0;
  v_keep uuid[] := '{}';
  v_id uuid;
  v_super uuid;
  v_old public.vat_rates;
  v_default uuid;
  -- the business is being made: its template may have brought rates that the copied services hold
  v_first boolean := p_workspace_id::text is not distinct from current_setting('deskilo.first_vat_rates', true);
  v_today date := public.workspace_today(p_workspace_id);
  v_named uuid[];
begin
  if not public.has_permission(p_workspace_id, 'manageBilling') then
    raise exception 'not the owner of this workspace' using errcode = 'DKN01';
  end if;
  if p_rates is null or jsonb_typeof(p_rates) <> 'array' then
    raise exception 'rates must be an array' using errcode = 'DKN02', detail = 'rates';
  end if;
  for v_rate in select * from jsonb_array_elements(p_rates) loop
    if coalesce((v_rate->>'is_default')::boolean, false) then
      v_defaults := v_defaults + 1;
    end if;
  end loop;
  if jsonb_array_length(p_rates) > 0
     and not v_first
     and exists (select 1 from public.vat_rates r where r.workspace_id = p_workspace_id) then
    perform public.require_feature(p_workspace_id, 'vatManagement');
  end if;
  if jsonb_array_length(p_rates) > 0 and v_defaults <> 1 then
    raise exception 'exactly one rate must be the default' using errcode = 'DKN02', detail = 'default_rate';
  end if;

  -- one save at a time: a rate found by its percentage still has it when it is written
  perform 1 from public.vat_rates r where r.workspace_id = p_workspace_id order by r.id for no key update;

  select coalesce(array_agg((e ->> 'id')::uuid), '{}') into v_named
    from jsonb_array_elements(p_rates) e where nullif(e ->> 'id', '') is not null;

  for v_rate in select * from jsonb_array_elements(p_rates) loop
    v_super := null;
    v_id := null;
    if nullif(v_rate->>'supersedes_id', '') is not null then
      select id into v_super from public.vat_rates
       where id = (v_rate->>'supersedes_id')::uuid and workspace_id = p_workspace_id;
    end if;
    if (v_rate->>'id') is not null and (v_rate->>'id') <> '' then
      v_id := (v_rate->>'id')::uuid;
      -- #2356 — a percent in force while an invoice was issued is history:
      -- the new value is a new version, never an edit of this one.
      select * into v_old from public.vat_rates
       where id = v_id and workspace_id = p_workspace_id;
      if v_old.id is not null
         and v_old.percent <> (v_rate->>'percent')::numeric
         and v_old.valid_from <= v_today
         and exists (select 1 from public.invoices i
                      where i.workspace_id = p_workspace_id
                        and i.issued_at >= v_old.valid_from
                        and (v_old.valid_to is null or i.issued_at < v_old.valid_to)) then
        raise exception using errcode = 'DKV01',
          message = format('vat_rate_versioned: %s is on issued invoices; change it by law from a date', v_old.label);
      end if;
      update public.vat_rates
         set label = v_rate->>'label',
             group_key = coalesce(nullif(v_rate->>'group_key', ''), group_key),
             outside_base = coalesce((v_rate->>'outside_base')::boolean, false),
             exemption_reason = left(coalesce(v_rate->>'exemption_reason', ''), 200),
             percent = (v_rate->>'percent')::numeric,
             category = coalesce(v_rate->>'category', 'S'),
             is_default = false,
             active = coalesce((v_rate->>'active')::boolean, true),
             valid_from = coalesce((nullif(v_rate->>'valid_from', ''))::date, valid_from),
             valid_to = (nullif(v_rate->>'valid_to', ''))::date,
             supersedes_id = case when v_rate ? 'supersedes_id' then v_super else supersedes_id end
       where id = v_id and workspace_id = p_workspace_id;
    elsif nullif(v_rate->>'supersedes_id', '') is null and nullif(v_rate->>'valid_to', '') is null
          and coalesce((nullif(v_rate->>'valid_from', ''))::date, v_today) <= v_today then
      -- The same name, percentage and category is the same rate: one that is there and in its time is in use again, so what
      -- points at it stays right. One that ended is history, one that starts later is a change to come, and one the list
      -- names by its id is that line's. Of several rows that are off, the latest was the last in use.
      select r.id into v_id from public.vat_rates r
       where r.workspace_id = p_workspace_id and r.label = v_rate->>'label'
         and r.percent = (v_rate->>'percent')::numeric(9,6)
         and r.category = coalesce(v_rate->>'category', 'S')
         and r.valid_to is null and r.valid_from <= v_today
         and r.id <> all (v_named || v_keep)
       order by r.active desc, r.valid_from desc, r.created_at desc, r.id
       limit 1;
      -- it keeps the day it started: what was sold before it had another rate
      update public.vat_rates
         set group_key = coalesce(nullif(v_rate->>'group_key', ''), group_key),
             outside_base = coalesce((v_rate->>'outside_base')::boolean, outside_base),
             exemption_reason = coalesce(left(v_rate->>'exemption_reason', 200), exemption_reason),
             is_default = false,
             active = coalesce((v_rate->>'active')::boolean, true)
       where id = v_id;
    end if;
    if v_id is null then
      insert into public.vat_rates
        (workspace_id, label, percent, category, is_default, active, group_key, outside_base, exemption_reason,
         valid_from, valid_to, supersedes_id)
      values (
        p_workspace_id,
        v_rate->>'label',
        (v_rate->>'percent')::numeric,
        coalesce(v_rate->>'category', 'S'),
        false,
        coalesce((v_rate->>'active')::boolean, true),
        coalesce(nullif(v_rate->>'group_key', ''), 'standard'),
        coalesce((v_rate->>'outside_base')::boolean, false),
        left(coalesce(v_rate->>'exemption_reason', ''), 200),
        coalesce((nullif(v_rate->>'valid_from', ''))::date, '1900-01-01'::date),
        (nullif(v_rate->>'valid_to', ''))::date,
        v_super)
      returning id into v_id;
    end if;
    v_keep := v_keep || v_id;
    if coalesce((v_rate->>'is_default')::boolean, false) then
      v_default := v_id;
    end if;
  end loop;

  update public.vat_rates set active = v_first and active, is_default = false
   where workspace_id = p_workspace_id and not (id = any(v_keep));

  update public.vat_rates set is_default = true where id = v_default and workspace_id = p_workspace_id;
end;
$$;
revoke execute on function public.set_vat_rates(uuid, jsonb) from public, anon;
grant execute on function public.set_vat_rates(uuid, jsonb) to authenticated;

select public.set_deskilo_schema_version(1573);
