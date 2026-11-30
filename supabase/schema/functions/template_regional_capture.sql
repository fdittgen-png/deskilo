-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.template_regional_capture()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_currency text;
begin
  if new.owner_workspace_id is null then
    return new;
  end if;
  if tg_op = 'INSERT' or new.configuration is distinct from old.configuration
     or new.floor_plan is distinct from old.floor_plan then
    select jsonb_strip_nulls(jsonb_build_object(
             'country_code', case when upper(w.country_code) ~ '^[A-Z]{2}$' then upper(w.country_code) end,
             'currency_code', case when upper(w.currency_code) ~ '^[A-Z]{3}$' then upper(w.currency_code) end,
             'timezone', nullif(w.timezone, ''),
             'locale', case when lower(w.default_locale) ~ '^[a-z]{2}$' then lower(w.default_locale) end)),
           case when upper(w.currency_code) ~ '^[A-Z]{3}$' then upper(w.currency_code) end
      into new.regional, v_currency
      from public.workspaces w where w.id = new.owner_workspace_id;
    if new.regional is null or new.regional = '{}'::jsonb then
      new.regional := '{}'::jsonb;
    else
      new.regional := new.regional || jsonb_build_object('origin', 'source_workspace');
    end if;
    new.plan_prices := '{}'::jsonb;
    if v_currency is not null and 'floor_plan' = any (new.entities) then
      new.plan_prices := jsonb_build_object('currency', v_currency, 'levels',
        public.template_plan_price_tree(public.export_floor_plan(new.owner_workspace_id)));
    end if;
  end if;
  return new;
end;
$function$
