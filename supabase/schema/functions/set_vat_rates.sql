-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_vat_rates(p_workspace_id uuid, p_rates jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$
