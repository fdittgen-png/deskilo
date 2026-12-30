-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.require_rights_handed_on(p_giver uuid, p_added text[], p_agreed boolean DEFAULT false)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_held_back text[] := public.rights_not_handed_on(p_giver, p_added);
begin
  if cardinality(v_held_back) = 0 then return; end if;
  if p_agreed then
    raise exception 'whoever asked for this change may no longer make it' using errcode = 'DK409',
      detail = jsonb_build_object('reason', 'asker_may_no_longer', 'rights', to_jsonb(v_held_back))::text;
  end if;
  perform public.refuse('DKN01', jsonb_build_object('reason', 'rights_not_handed_on', 'rights', to_jsonb(v_held_back)),
    'only what one holds can be handed on');
end
$function$
