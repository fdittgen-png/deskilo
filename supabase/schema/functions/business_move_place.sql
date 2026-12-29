-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_move_place(p_pass text, p_business uuid, p_label text, p_country text, p_key text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v public.business_places;
  v_address text := public.instance_own_origin();
begin
  if not public.business_move_pass_good(p_pass) then return public.business_move_no_pass(); end if;
  if v_address is null then return public.business_move_no('no_address', 'this server does not know its own https address yet: set it up first'); end if;
  if exists (select 1 from public.workspaces w where w.id = p_business) then
    return public.business_move_no('is_here', 'a business with this number is on this server');
  end if;
  if coalesce(char_length(btrim(p_label)), 0) not between 1 and 200 or not coalesce(public.country_code_ok(p_country, false), false)
     or coalesce(char_length(p_key), 0) not between 1 and 2000 then
    return public.business_move_no('place_words', 'give the name of this server, its country as two capitals and its publishable key');
  end if;
  insert into public.business_places (business_id, server, address, label, country, publishable_key, hand_back)
  values (p_business, public.installation_id(), v_address, btrim(p_label), p_country, p_key, public.business_move_secret())
  on conflict (business_id) where started_at is null and handed_back_at is null do nothing
  returning * into v;
  if v.id is null then
    select * into v from public.business_places p where p.business_id = p_business and p.started_at is null and p.handed_back_at is null;
  else
    perform public.business_move_note('place_made', jsonb_build_object('business', p_business, 'place', v.id));
  end if;
  return jsonb_build_object('format', 1, 'place', v.id, 'business', v.business_id, 'server', v.server, 'address', v.address, 'key', v.publishable_key,
                            'name', v.label, 'country', v.country, 'hand_back', public.business_move_print(v.hand_back));
end
$function$
