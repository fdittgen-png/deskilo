-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_move_codes_make(p_departure uuid, p_rooms uuid[])
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  -- whoever has a sign-in here goes on with a new code: no unused one of an earlier server travels for their record
  perform public.business_move_codes_void(array(select m.id from public.members m where m.workspace_id = any (p_rooms) and m.user_id is not null));
  delete from public.business_move_codes where departure_id = p_departure;
  insert into public.business_move_codes (departure_id, user_id, code)
  select p_departure, u.user_id, encode(extensions.gen_random_bytes(16), 'hex')
    from (select distinct m.user_id from public.members m where m.workspace_id = any (p_rooms) and m.user_id is not null) u;
  return (select coalesce(jsonb_object_agg(m.id, public.business_move_print(c.code)), '{}')
            from public.members m join public.business_move_codes c on c.user_id = m.user_id and c.departure_id = p_departure
           where m.workspace_id = any (p_rooms));
end
$function$
