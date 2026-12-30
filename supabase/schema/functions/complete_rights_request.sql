-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.complete_rights_request(p_request_id uuid, p_outcome jsonb, p_refusal_reason text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_row public.rights_requests;
begin
  select * into v_row from public.rights_requests where id = p_request_id;
  if v_row.id is null or not public.rights_controller(v_row.workspace_id) then
    raise exception 'only the space''s controller decides a rights request';
  end if;
  if v_row.status in ('completed', 'refused') then
    raise exception 'a closed rights request stays closed';
  end if;
  if p_refusal_reason is not null then
    if char_length(btrim(p_refusal_reason)) < 10 then
      raise exception 'a refusal states its reason';
    end if;
  elsif p_outcome is null or not public.rights_outcome_valid(p_outcome) then
    raise exception 'an outcome names each store as removed, corrected, restricted, retained (with basis and period), pending_external or failed';
  end if;
  update public.rights_requests
     set status = case when p_refusal_reason is null then 'completed' else 'refused' end,
         outcome = p_outcome,
         refusal_reason = btrim(p_refusal_reason),
         decided_by = auth.uid(),
         completed_at = public.business_now(v_row.workspace_id)
   where id = p_request_id
  returning * into v_row;
  return to_jsonb(v_row);
end $function$
