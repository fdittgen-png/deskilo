-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_supplier_told_of_refusals_v1(p_workspace_id uuid, p_link_id uuid, p_on boolean, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_link public.party_links;
begin
  perform public.interworkspace_request(p_request_id);
  if public.has_permission(p_workspace_id, 'approveExpenses') is not true or not public.may_tell_supplier_refusals(p_workspace_id) then
    raise exception 'what a supplier is told is settled by whoever answers the inbox of bills' using errcode = 'DKN01';
  end if;
  if p_on is null then raise exception 'on or off is required' using errcode = 'DKQ06', detail = 'on'; end if;
  select l.* into v_link from public.party_links l
   where l.id = p_link_id and l.workspace_id = p_workspace_id and l.subject_kind = 'supplier' for update;
  if v_link.id is null then raise exception 'unknown link' using errcode = 'DKQ01'; end if;
  if p_on and v_link.state <> 'confirmed' then raise exception 'the link is not confirmed' using errcode = 'DKQ22', detail = 'no_link'; end if;
  update public.party_links l set tells_refusals_since = case when p_on then now() end
   where l.id = p_link_id and (l.tells_refusals_since is not null) <> p_on;
  return jsonb_build_object('link_id', p_link_id, 'tells_refusals', p_on);
end;
$function$
