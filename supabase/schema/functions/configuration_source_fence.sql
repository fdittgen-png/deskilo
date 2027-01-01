-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.configuration_source_fence(p_workspace_id uuid, p_configuration jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  v_ws jsonb := coalesce(p_configuration->'workspace', '{}'::jsonb);
  v_t jsonb := coalesce(p_configuration->'tables', '{}'::jsonb);
  v_currency text;
  v_country text;
  v_src_currency text;
  v_src_country text;
  v_refused jsonb := '[]'::jsonb;
  v_entity jsonb;
  v_key text;
  v_present boolean;
  v_here jsonb;
  v_rates jsonb;
begin
  if jsonb_typeof(v_ws) <> 'object' or jsonb_typeof(v_t) <> 'object' then
    -- the importer refuses a malformed payload itself
    return jsonb_build_object('configuration', p_configuration, 'refused', v_refused);
  end if;
  select upper(w.currency_code), upper(w.country_code) into v_currency, v_country
    from public.workspaces w where w.id = p_workspace_id;
  v_src_currency := upper(nullif(btrim(v_ws->>'currency_code'), ''));
  v_src_country := upper(nullif(btrim(v_ws->>'country_code'), ''));

  for v_entity in select value from jsonb_array_elements(public.deployable_entities()) loop
    if (v_src_currency is not null and v_src_currency is distinct from v_currency
          and (v_entity->'requires') ? 'vat')
       or (v_src_country is not null and v_src_country is distinct from v_country
          and v_entity->>'key' = 'vat') then
      v_present := false;
      for v_key in select jsonb_array_elements_text(v_entity->'tables') loop
        v_present := v_present or not public.configuration_rows_keyed(v_t->v_key) and coalesce(v_t->v_key, 'null') not in ('null', '[]', '{}', '""');
        v_t := public.configuration_rows_fence(v_t, v_key);
      end loop;
      for v_key in select jsonb_array_elements_text(v_entity->'workspace_keys') loop
        v_present := v_present or coalesce(v_ws->v_key, 'null') not in ('null', '[]', '{}', '""');
        v_ws := v_ws - v_key;
      end loop;
      -- named only when the payload held something of it
      if v_present then
        v_refused := v_refused || jsonb_build_array(case when v_entity->>'key' = 'vat'
          then jsonb_build_object('entity', 'vat', 'code', 'country',
                 'source', v_src_country, 'target', v_country,
                 'reason', format('the configuration''s tax rates are those of %s and this business is in %s',
                                  v_src_country, v_country))
          else jsonb_build_object('entity', v_entity->>'key', 'code', 'currency',
                 'source', v_src_currency, 'target', v_currency,
                 'reason', format('the configuration is priced in %s and this business in %s',
                                  v_src_currency, v_currency)) end);
      end if;
    end if;
  end loop;

  -- a rate that was removed and added again stands twice: the one in use is the one that arrives
  if jsonb_typeof(v_t->'vat_rates') = 'array' then
    select coalesce(jsonb_agg(x.value order by x.ordinality), '[]'::jsonb) into v_rates from (
      select distinct on (e.value->>'label', (e.value->>'percent')::numeric) e.value, e.ordinality
        from jsonb_array_elements(v_t->'vat_rates') with ordinality e
       order by e.value->>'label', (e.value->>'percent')::numeric,
                (coalesce((e.value->>'active')::boolean, true) and coalesce(nullif(e.value->>'valid_to', '')::date >= public.workspace_today(p_workspace_id), true)) desc,
                e.ordinality desc) x;
    v_t := v_t || jsonb_build_object('vat_rates', v_rates);
  end if;
  -- what a tax rate was chosen for arrives without the rate where this business cannot use it
  if v_src_country is not null then
    v_rates := public.configuration_rates_fence(p_workspace_id, v_ws, v_t);
    v_ws := v_rates->'workspace'; v_t := v_rates->'tables'; v_refused := v_refused || (v_rates->'refused');
  end if;

  -- a day on which another country is closed is none here; the holidays worked out for this business are
  if v_src_country is not null and v_src_country is distinct from v_country and jsonb_typeof(v_t->'closure_days') = 'array' then
    select coalesce(jsonb_agg(e.value order by e.ordinality), '[]'::jsonb) into v_here
      from jsonb_array_elements(v_t->'closure_days') with ordinality e
     where case when jsonb_typeof(p_configuration->'holidays_here') = 'array' then p_configuration->'holidays_here' else '[]'::jsonb end ? (e.value->>'day');
    if jsonb_array_length(v_here) < jsonb_array_length(v_t->'closure_days') then
      v_refused := v_refused || jsonb_build_array(jsonb_build_object('entity', 'closure_days', 'code', 'holidays_elsewhere',
        'source', v_src_country, 'target', v_country,
        'reason', format('the configuration''s closing days are those of %s and this business is in %s', v_src_country, v_country)));
      v_t := case when v_here = '[]'::jsonb then v_t - 'closure_days' else v_t || jsonb_build_object('closure_days', v_here) end;
    end if;
  end if;

  -- a validation threshold is an amount: in another currency each policy
  -- carries the target's own threshold for its event type, so a mirror that
  -- deletes and re-inserts the policies keeps it too; a policy the target
  -- does not have yet arrives with none (every amount asks)
  if v_src_currency is not null and v_src_currency is distinct from v_currency
     and jsonb_typeof(v_t->'validation_policies') = 'array'
     and exists (select 1 from jsonb_array_elements(v_t->'validation_policies') e where e.value ? 'min_amount_cents') then
    v_t := jsonb_set(v_t, '{validation_policies}',
      (select coalesce(jsonb_agg(case when own.min_amount_cents is not null
                                      then e.value || jsonb_build_object('min_amount_cents', own.min_amount_cents)
                                      else e.value - 'min_amount_cents' end
                                 order by e.ordinality), '[]'::jsonb)
         from jsonb_array_elements(v_t->'validation_policies') with ordinality e
         left join public.validation_policies own
           on own.workspace_id = p_workspace_id and own.event_type = e.value->>'event_type'));
    v_refused := v_refused || jsonb_build_array(jsonb_build_object(
      'entity', 'validation_rules', 'field', 'min_amount_cents', 'code', 'currency',
      'source', v_src_currency, 'target', v_currency,
      'reason', format('a validation threshold in %s is not one in %s: this business keeps its own, and a policy new to it asks for every amount',
                       v_src_currency, v_currency)));
  end if;

  -- #4042: plans are retired and no configuration brings them
  v_t := v_t - 'plans';
  v_ws := v_ws - 'currency_code' - 'country_code';
  return jsonb_build_object(
    'configuration', p_configuration || jsonb_build_object('workspace', v_ws, 'tables', v_t),
    'refused', v_refused);
end;
$function$
