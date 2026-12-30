-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.extend_rights_request(p_request_id uuid, p_reason text)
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
    raise exception 'only the space''s controller extends a rights request';
  end if;
  if v_row.status <> 'received' then
    raise exception 'only an open request that was never extended can be extended';
  end if;
  if (public.business_now(v_row.workspace_id) at time zone v_row.timezone)::date > v_row.due_on then
    raise exception 'an extension is notified within the first month, not after it';
  end if;
  if p_reason is null or char_length(btrim(p_reason)) < 10 then
    raise exception 'an extension states its reason';
  end if;
  update public.rights_requests
     set extended_due_on = public.rights_due_on(received_at, timezone, 3),
         extension_reason = btrim(p_reason),
         extension_noticed_at = public.business_now(v_row.workspace_id),
         status = 'extended'
   where id = p_request_id
  returning * into v_row;
  return to_jsonb(v_row);
end $function$
