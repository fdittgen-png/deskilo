-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.payment_term_net_profile(p_workspace_id uuid, p_days integer)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_id uuid;
begin
  if p_workspace_id is null or p_days is null then
    return null;
  end if;
  insert into public.payment_term_profiles (workspace_id, code, built_in, sort_order, due_days)
  values (p_workspace_id, 'net_' || p_days, true, 500 + p_days, p_days)
  on conflict (workspace_id, code) do nothing;
  select p.id into v_id from public.payment_term_profiles p where p.workspace_id = p_workspace_id and p.code = 'net_' || p_days;
  return v_id;
end;
$function$
