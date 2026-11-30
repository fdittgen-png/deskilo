-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.retention_rule_for(p_workspace_id uuid, p_class text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_country text;
  v_rule jsonb;
  v_years int;
begin
  select w.country_code into v_country from public.workspaces w where w.id = p_workspace_id;
  v_rule := public.retention_rule_of(v_country, p_class);
  if v_rule is null then return null; end if;
  if upper(btrim(coalesce(v_country, ''))) = 'US' then
    v_years := coalesce((public.setting_value(p_workspace_id, 'retention.us_years') #>> '{}')::int, 0);
    -- Only a longer period replaces the rule; a shorter one changes nothing.
    if v_years > (v_rule ->> 'years')::int then
      v_rule := v_rule || jsonb_build_object('years', v_years, 'from', 'document_date', 'source',
        'the space''s own setting retention.us_years');
    end if;
  end if;
  return v_rule;
end;
$function$
