-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_card_follows_the_move()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_business uuid := case when tg_op = 'DELETE' then old.workspace_id else new.workspace_id end;
  v_lets text := coalesce(current_setting('deskilo.rest_lets', true), '');
begin
  -- the business rests, and its card is a copy this server keeps for strangers: the guard lets this one change pass
  perform set_config('deskilo.rest_lets', v_business::text, true);
  update public.public_workspace_cards c set shown = not public.business_moved_away(v_business)
   where c.workspace_id = v_business and c.shown = public.business_moved_away(v_business);
  perform set_config('deskilo.rest_lets', v_lets, true);
  return null;
end
$function$
