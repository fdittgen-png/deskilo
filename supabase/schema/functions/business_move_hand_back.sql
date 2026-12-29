-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_move_hand_back(p_pass text, p_place uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v public.business_places;
begin
  if not public.business_move_pass_good(p_pass) then return public.business_move_no_pass(); end if;
  select * into v from public.business_places p where p.id = p_place for update;
  if v.id is null then return public.business_move_no('no_place', 'there is no such place on this server'); end if;
  if v.started_at is not null then return public.business_move_no('started', 'the business started here: only a new move leads back'); end if;
  if v.handed_back_at is null then
    update public.business_places set handed_back_at = now() where id = v.id;
    perform public.business_move_note('handed_back', jsonb_build_object('business', v.business_id, 'place', v.id));
  end if;
  return jsonb_build_object('move', v.move_id, 'again', v.handed_back_at is not null);
end
$function$
