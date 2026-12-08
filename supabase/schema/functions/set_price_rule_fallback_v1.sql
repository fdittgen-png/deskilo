-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_price_rule_fallback_v1(p_workspace_id uuid, p_kind text, p_id uuid, p_on boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.command_actor(p_workspace_id, 'manageBilling', 'spaceRental',
                                'only someone who manages billing prices a rental', 'renting out spaces is not switched on',
                                'DKK40');
  if p_kind not in ('office', 'desk', 'seat') or not public.price_rule_place_ours(p_workspace_id, p_kind, p_id) then
    raise exception 'an office, a table or a seat of this business' using errcode = 'DKK41',
          detail = 'price_rule_place_unknown';
  end if;
  delete from public.price_rule_fallbacks f
   where f.workspace_id = p_workspace_id and coalesce(f.office_id, f.desk_id, f.seat_id) = p_id;
  if p_on then
    insert into public.price_rule_fallbacks (workspace_id, office_id, desk_id, seat_id)
    values (p_workspace_id, case when p_kind = 'office' then p_id end, case when p_kind = 'desk' then p_id end,
            case when p_kind = 'seat' then p_id end);
  end if;
end;
$function$
