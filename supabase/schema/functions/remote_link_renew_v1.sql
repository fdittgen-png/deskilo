-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_link_renew_v1(p_link_id uuid, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  l public.remote_business_links := public.remote_link_mine(p_link_id, false, true);
begin
  if l.state = 'ended' or l.active_at is null then
    perform public.refuse('DKR12', jsonb_build_object('state', l.state), 'only a link both agreed to gets new keys');
  end if;
  return public.remote_link_invitation_put(l.workspace_id, l.side, coalesce(l.supplier_id, l.member_id), p_request_id,
    (select m.id from public.members m where m.workspace_id = l.workspace_id and m.user_id = auth.uid() and m.status = 'active'), p_link_id);
end;
$function$
