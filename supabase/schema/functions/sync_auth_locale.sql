-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.sync_auth_locale(p_user uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_locale text := public.account_auth_locale(p_user);
begin
  begin
    update auth.users
       set raw_user_meta_data = case
             when v_locale is null then coalesce(raw_user_meta_data, '{}'::jsonb) - 'locale'
             else coalesce(raw_user_meta_data, '{}'::jsonb) || jsonb_build_object('locale', v_locale)
           end
     where id = p_user
       and (raw_user_meta_data ->> 'locale') is distinct from v_locale;
  exception when others then
    -- The save that changed the language stands; the next one writes it.
    raise warning 'the language of account % was not written to its Auth metadata: % (%)',
      p_user, sqlerrm, sqlstate;
  end;
end;
$function$
