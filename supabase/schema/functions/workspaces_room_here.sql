-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspaces_room_here()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_limit integer;
  v_businesses integer;
begin
  if new.pair_id is not null and exists (select 1 from public.workspaces w where w.pair_id = new.pair_id) then
    return new;
  end if;
  -- the lock comes before the count: of two creations at once, the second counts the first
  perform pg_advisory_xact_lock(hashtextextended('instance.max_businesses', 0));
  v_limit := (public.setting_value(null, 'instance.max_businesses') #>> '{}')::integer;
  v_businesses := public.instance_business_count() + 1;
  if auth.uid() is not null then
    if public.setting_value(null, 'instance.new_businesses') = '"closed"'::jsonb then
      perform public.refuse('DKR05', jsonb_build_object('reason', 'closed'), 'this server takes no new businesses');
    elsif v_businesses > v_limit then
      perform public.refuse('DKR05', jsonb_build_object('reason', 'full'), 'this server is full');
    end if;
  end if;
  if v_businesses >= v_limit or v_businesses * 100 >= v_limit * 80 then
    -- a notice that cannot be written never costs somebody the business
    begin
      perform public.instance_notify_operators(
        case when v_businesses >= v_limit then 'instance_businesses_full' else 'instance_businesses_nearly_full' end,
        -- one notice per operator and subject: the number in it lets a changed limit tell again
        format(case when v_businesses >= v_limit then '%s businesses: full' else '%s businesses: 80 percent' end, v_limit),
        jsonb_build_object('businesses', v_businesses, 'limit', v_limit));
    exception when others then
      raise warning 'the operators were not told how full the server is: %', sqlerrm;
    end;
  end if;
  return new;
end;
$function$
