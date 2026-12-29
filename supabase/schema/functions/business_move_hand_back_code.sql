-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_move_hand_back_code(p_pass text, p_place uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v public.business_places;
begin
  if not public.business_move_pass_good(p_pass) then return public.business_move_no_pass(); end if;
  select * into v from public.business_places p where p.id = p_place;
  if v.handed_back_at is null or exists (select 1 from public.business_moves m where m.id = v.move_id) then
    return public.business_move_no('not_handed_back', 'the copy was not handed back');
  end if;
  return jsonb_build_object('code', v.hand_back, 'place', v.id, 'handed_back_at', v.handed_back_at);
end
$function$
