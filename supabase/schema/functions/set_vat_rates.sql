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
begin
  if not public.has_permission(p_workspace_id, 'manageBilling') then
    raise exception 'not the owner of this workspace' using errcode = 'DKN01';
  end if;
  if p_rates is null or jsonb_typeof(p_rates) <> 'array' then
    raise exception 'rates must be an array';
  end if;
  for v_rate in select * from jsonb_array_elements(p_rates) loop
    if coalesce((v_rate->>'is_default')::boolean, false) then
      v_defaults := v_defaults + 1;
    end if;
  end loop;
  if jsonb_array_length(p_rates) > 0
     and p_workspace_id::text is distinct from current_setting('deskilo.first_vat_rates', true)
     and exists (select 1 from public.vat_rates r where r.workspace_id = p_workspace_id) then
    perform public.require_feature(p_workspace_id, 'vatManagement');
  end if;
  if jsonb_array_length(p_rates) > 0 and v_defaults <> 1 then
    raise exception 'exactly one rate must be the default';
  end if;

  for v_rate in select * from jsonb_array_elements(p_rates) loop
    v_super := null;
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
         and v_old.valid_from <= public.workspace_today(p_workspace_id)
         and exists (select 1 from public.invoices i
                      where i.workspace_id = p_workspace_id
                        and i.issued_at >= v_old.valid_from
                        and (v_old.valid_to is null or i.issued_at < v_old.valid_to)) then
        raise exception 'vat_rate_versioned: % is on issued invoices; change it by law from a date', v_old.label
          using errcode = 'DKV01';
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
    else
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
  end loop;

  update public.vat_rates set active = false, is_default = false
   where workspace_id = p_workspace_id and not (id = any(v_keep));

  for v_rate in select * from jsonb_array_elements(p_rates) loop
    if coalesce((v_rate->>'is_default')::boolean, false) then
      update public.vat_rates set is_default = true
       where workspace_id = p_workspace_id
         and (case when (v_rate->>'id') is not null and (v_rate->>'id') <> ''
                   then id = (v_rate->>'id')::uuid
                   else label = v_rate->>'label'
                        and percent = (v_rate->>'percent')::numeric end);
    end if;
  end loop;
end;
$function$
