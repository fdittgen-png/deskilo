-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.create_organisation_house_once(p_organisation uuid, p_name text, p_country text, p_currency text, p_timezone text, p_language text, p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_head public.workspaces;
  v_house uuid;
  v_country text := upper(btrim(coalesce(p_country, '')));
  v_currency text := upper(btrim(coalesce(p_currency, '')));
  v_same_currency boolean;
  v_same_country boolean;
  v_cfg jsonb;
  v_fenced jsonb := public.organisation_house_fenced_amounts();
  v_tables jsonb := '{}'::jsonb;
  v_table text;
  v_rows jsonb;
  v_row jsonb;
  v_col text;
  v_hints jsonb := '{}'::jsonb;
  v_flags jsonb := '{}'::jsonb;
  v_flag record;
  v_priced int := 0;
  v_added uuid[];
  v_carried jsonb;
  v_existing public.organisation_houses;
  v_prior uuid;
begin
  select w.* into v_head from public.workspaces w
    join public.organisations o on o.head_workspace_id = w.id
   where o.id = p_organisation;
  perform public.organisation_owner_check(v_head.id);
  perform public.organisation_feature_check(v_head.id);
  if nullif(btrim(p_language), '') is not null and not public.document_language_supported(btrim(p_language)) then
    raise exception 'the language is one of en, fr, de, es, it' using errcode = 'DKN02', detail = 'language';
  end if;

  -- a request id answers one house: one the caller already used for another
  -- business answers nothing here
  select r.created_workspace_id into v_prior from public.workspace_creation_requests r
   where r.created_by = auth.uid() and r.client_request_id = p_client_request_id;
  if found and not exists (select 1 from public.organisation_houses h where h.workspace_id = v_prior) then
    raise exception 'this request id already created another business' using errcode = 'DKN02', detail = 'request_id';
  end if;

  -- the business, as any the caller creates; the same request answers the same house
  v_house := public.create_workspace_once(
    p_client_request_id, p_name, v_country, v_currency, p_timezone,
    v_head.environment, false, null, null);
  select * into v_existing from public.organisation_houses where workspace_id = v_house;
  if v_existing.workspace_id is not null then
    return jsonb_build_object('workspace_id', v_house, 'carried', v_existing.carried);
  end if;
  update public.workspaces w
     set default_locale = coalesce(nullif(btrim(p_language), ''), w.default_locale)
   where w.id = v_house;
  perform public.organisation_place(v_house, p_organisation);

  -- the head's other owners, once, as co-owners: a copy at birth, not a mirror
  with added as (
    insert into public.members (workspace_id, user_id, is_owner, is_admin, co_owner, status, subscription_pct)
    select v_house, m.user_id, false, true, 'active', 'active', 0
      from public.members m
     where m.workspace_id = v_head.id and m.status = 'active'
       and (m.is_owner or m.co_owner = 'active')
       and m.user_id is not null and m.user_id <> auth.uid()
    on conflict do nothing
    returning user_id)
  select coalesce(array_agg(user_id), '{}') into v_added from added;

  -- the features the house's country offers, as the head has them
  for v_flag in select key, value from jsonb_each(coalesce(v_head.feature_flags, '{}'::jsonb)) loop
    if public.feature_available_in(v_country, v_flag.key) then
      v_flags := v_flags || jsonb_build_object(v_flag.key, v_flag.value);
    end if;
  end loop;
  perform public.feature_flags_write(v_house, public.feature_flags_without_marks(v_flags), null, '{"source": "creation"}'::jsonb);

  -- the head's configuration, fenced
  v_cfg := public.export_workspace_configuration(v_head.id);
  v_same_currency := upper(v_head.currency_code) = v_currency;
  v_same_country := upper(v_head.country_code) = v_country;
  for v_table in select jsonb_object_keys(v_fenced) loop
    if v_table = 'closure_days' and not v_same_country then continue; end if;
    v_rows := '[]'::jsonb;
    for v_row in select value from jsonb_array_elements(coalesce(v_cfg->'tables'->v_table, '[]'::jsonb)) loop
      if v_table in ('services', 'packages') then
        -- priced: inactive, no rate, the head's rate category as a hint
        if v_row->>'vat_rate' is not null then
          v_hints := v_hints || jsonb_build_object(v_table || ':' || (v_row->>'name'),
            (select r.category from public.vat_rates r
              where r.workspace_id = v_head.id and r.label = v_row->>'vat_rate' limit 1));
        end if;
        v_row := (v_row - 'vat_rate') || jsonb_build_object('active', false);
        v_priced := v_priced + 1;
      end if;
      -- every fenced amount: kept in the same currency, 0 in another
      if not v_same_currency then
        for v_col in select jsonb_array_elements_text(v_fenced->v_table) loop
          if v_row ? v_col then v_row := v_row || jsonb_build_object(v_col, 0); end if;
        end loop;
      end if;
      v_rows := v_rows || jsonb_build_array(v_row);
    end loop;
    v_tables := v_tables || jsonb_build_object(v_table, v_rows);
  end loop;
  perform public.import_workspace_configuration(v_house, jsonb_build_object(
    'workspace', jsonb_strip_nulls(jsonb_build_object(
      'booking_rules', v_cfg->'workspace'->'booking_rules',
      'desk_opacity', v_cfg->'workspace'->'desk_opacity',
      'role_permissions', v_cfg->'workspace'->'role_permissions',
      'dunning_rules', v_cfg->'workspace'->'dunning_rules')),
    'tables', v_tables), 'merge');

  v_carried := jsonb_build_object(
    'services', jsonb_array_length(v_tables->'services'),
    'packages', jsonb_array_length(v_tables->'packages'),
    'validation_policies', jsonb_array_length(v_tables->'validation_policies'),
    'document_design', 'not carried',
    'document_links', 'not carried',
    'closure_days', coalesce(jsonb_array_length(v_tables->'closure_days'), 0),
    'features', (select count(*) from jsonb_object_keys(v_flags)),
    'amounts_kept', v_same_currency,
    'rate_hints', v_hints);
  insert into public.organisation_houses
    (workspace_id, organisation_id, head_workspace_id, carried, co_owners_added, prices_pending)
  values (v_house, p_organisation, v_head.id, v_carried, v_added, v_priced > 0);
  return jsonb_build_object('workspace_id', v_house, 'carried', v_carried);
end;
$function$
