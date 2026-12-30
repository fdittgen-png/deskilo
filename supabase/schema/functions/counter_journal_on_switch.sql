-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_journal_on_switch()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_was boolean := public.feature_effective_in(old.feature_flags, 'counterIscaFr') and public.feature_available_in_on(old.country_code, 'counterIscaFr', public.business_country_day(old.id));
  v_is boolean := public.feature_effective_in(new.feature_flags, 'counterIscaFr') and public.feature_available_in_on(new.country_code, 'counterIscaFr', public.business_country_day(new.id));
begin
  if v_was is distinct from v_is then
    perform public.counter_journal_append(new.id, 'business', 'parameter_changed', null,
      jsonb_build_object('feature', 'counterIscaFr', 'on', v_is, 'country', new.country_code));
  end if;
  return new;
end;
$function$
