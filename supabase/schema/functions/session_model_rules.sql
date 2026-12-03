-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_model_rules()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if tg_op = 'UPDATE' and new.workspace_id <> old.workspace_id then
    raise exception 'a session model row stays with its business' using errcode = 'DKO01', detail = 'business_fixed';
  end if;
  if auth.uid() is not null
     and not public.feature_effective(case when tg_op = 'DELETE' then old.workspace_id else new.workspace_id end, 'sessions') then
    raise exception 'the sessions are off' using errcode = 'DKN01';
  end if;
  return case when tg_op = 'DELETE' then old else new end;
end;
$function$
