-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_link_actor(p_workspace_id uuid, p_side text, p_agrees boolean, p_feature boolean DEFAULT true)
 RETURNS uuid
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_me uuid;
begin
  v_me := public.command_actor(p_workspace_id, case p_side when 'buyer' then 'managePurchases' else 'manageBillingCustomers' end,
                               case when p_feature then 'businessesOnOtherServers' end, 'not allowed to link this business');
  if p_agrees and not public.is_admin_of(p_workspace_id) then
    raise exception 'only an admin agrees to a link' using errcode = 'DKN01';
  end if;
  return v_me;
end;
$function$
