-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.confirm_counterpart_limit_v1(p_workspace_id uuid, p_link_id uuid, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if public.interworkspace_limit_link(p_workspace_id, p_link_id, p_request_id, false) = 'seller' then
    update public.billing_party_links l set auto_limit_notice = false where l.id = p_link_id and l.auto_limit_notice;
  else
    update public.party_links l set auto_limit_notice = false where l.id = p_link_id and l.auto_limit_notice;
  end if;
  return public.interworkspace_limit_at(p_link_id);
end;
$function$
