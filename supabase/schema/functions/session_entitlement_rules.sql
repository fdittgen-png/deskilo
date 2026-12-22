-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_entitlement_rules()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if tg_op = 'UPDATE' and new.workspace_id <> old.workspace_id then
    -- Raised here and not by public.refuse: this guard runs with the rights of whoever writes the row.
    raise exception 'a session entitlement row stays with its business' using errcode = 'DKO03', detail = '{"reason": "business_fixed"}';
  end if;
  -- a member writing the table directly (its row policies) while the feature is off; a server command or trigger runs as
  -- its owner, never as `authenticated`, and is not refused here
  if current_user = 'authenticated' and auth.uid() is not null
     and not public.feature_effective(case when tg_op = 'DELETE' then old.workspace_id else new.workspace_id end, 'sessionPasses') then
    raise exception 'the session passes are off' using errcode = 'DKN01';
  end if;
  return case when tg_op = 'DELETE' then old else new end;
end;
$function$
