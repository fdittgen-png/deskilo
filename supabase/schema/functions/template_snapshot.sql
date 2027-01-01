-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.template_snapshot(p_template workspace_templates, p_workspace_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_tables jsonb := coalesce(p_template.configuration->'tables', '{}'::jsonb)
                    || jsonb_build_object('floor_plan', public.strip_template_plan(p_template.floor_plan));
  v_marker jsonb := p_template.configuration->'holidays';
  v_country text;
  v_tz text;
  v_years int;
  v_year int;
  v_days jsonb;
  v_refused jsonb := '[]'::jsonb;
begin
  if v_marker is not null and jsonb_typeof(v_marker) = 'object' and p_workspace_id is not null then
    select w.country_code, w.timezone into v_country, v_tz
      from public.workspaces w where w.id = p_workspace_id;
    v_country := coalesce(nullif(v_marker->>'country', ''), v_country);
    v_years := least(greatest(coalesce((v_marker->>'years')::int, 2), 1), 3);
    v_year := extract(year from public.business_now(p_workspace_id) at time zone coalesce(nullif(v_tz, ''), 'UTC'))::int;
    begin
      select coalesce(jsonb_agg(jsonb_build_object('day', h.day, 'reason', h.key) order by h.day), '[]'::jsonb)
        into v_days
        from generate_series(v_year, v_year + v_years - 1) y
       cross join lateral public.public_holidays(coalesce(v_country, ''), y) h
       where not exists (select 1 from public.invoices i
                          where i.workspace_id = p_workspace_id
                            and i.period = to_char(h.day, 'YYYY-MM'));
    exception when invalid_parameter_value then
      -- the app knows no holidays of this country: the rest is used, and what is missing is named
      v_days := '[]'::jsonb;
      v_refused := jsonb_build_array(jsonb_build_object('entity', 'closure_days', 'code', 'holidays', 'target', upper(coalesce(v_country, '')),
        'reason', format('the app has no public holidays for %s', upper(coalesce(v_country, '')))));
    end;
    v_tables := v_tables || jsonb_build_object('closure_days',
      coalesce(v_tables->'closure_days', '[]'::jsonb) || v_days);
  end if;
  return jsonb_build_object(
    -- the currency and the country it is right in: those of its owner, or of the region a built-in one states
    'workspace', coalesce(p_template.configuration->'workspace', '{}'::jsonb) || jsonb_strip_nulls(coalesce(
      (select jsonb_build_object('currency_code', o.currency_code, 'country_code', o.country_code)
         from public.workspaces o where o.id = p_template.owner_workspace_id),
      jsonb_build_object('currency_code', p_template.regional->>'currency_code', 'country_code', p_template.regional->>'country_code'))),
    'tables', v_tables,
    -- the days worked out for this very business, so that they are not taken for those of another country
    'holidays_here', coalesce((select jsonb_agg(e.value -> 'day') from jsonb_array_elements(v_days) e), '[]'::jsonb),
    'refused', v_refused);
end;
$function$
