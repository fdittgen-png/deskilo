-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.use_catalogue_give_back(p_use session_entitlement_uses, p_excess integer)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_n int := least(p_use.units, p_excess);
begin
  if p_use.legacy ->> 'table' = 'member_credit_uses' then
    if v_n = p_use.units then
      update public.member_credit_uses set released_at = public.business_now(p_use.workspace_id) where id = (p_use.legacy ->> 'id')::uuid;
    else
      update public.member_credit_uses set half_days = half_days - v_n where id = (p_use.legacy ->> 'id')::uuid;
    end if;
    return v_n;
  end if;
  if v_n = p_use.units then
    update public.session_entitlement_uses set state = 'given_back', given_back_at = public.business_now(p_use.workspace_id) where id = p_use.id;
  else
    update public.session_entitlement_uses set units = units - v_n where id = p_use.id;
  end if;
  update public.session_entitlements set sessions_left = sessions_left + v_n
   where id = p_use.entitlement_id and sessions_left is not null;
  return v_n;
end
$function$
