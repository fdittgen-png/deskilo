-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_actor(p_workspace_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
begin
  if auth.uid() is null or public.mcp_is_delegated() then
    raise exception 'not allowed to work the counter' using errcode = 'DKN01';
  end if;
  select m.id into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  if v_me is null or not public.has_permission(p_workspace_id, 'issueInvoices') then
    raise exception 'not allowed to work the counter' using errcode = 'DKN01';
  end if;
  if not public.feature_effective(p_workspace_id, 'counterReceipts') then
    raise exception 'counter receipts are off in this business' using errcode = 'DKG01';
  end if;
  return v_me;
end;
$function$
