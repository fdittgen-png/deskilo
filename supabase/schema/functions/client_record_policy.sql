-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.client_record_policy(p_workspace_id uuid, p_policy_id uuid, p_category text)
 RETURNS retention_policies
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_p public.retention_policies;
begin
  if p_policy_id is null then
    if p_category = 'sensitive' then
      raise exception 'a sensitive record is kept under a policy' using errcode = 'DKX06', detail = 'policy_required';
    end if;
    return null;
  end if;
  select * into v_p from public.retention_policies p
   where p.id = p_policy_id and p.workspace_id = p_workspace_id and p.retired_at is null;
  if v_p.id is null or v_p.category <> p_category then
    raise exception 'the policy does not keep records of this kind' using errcode = 'DKX06', detail = 'policy';
  end if;
  return v_p;
end;
$function$
