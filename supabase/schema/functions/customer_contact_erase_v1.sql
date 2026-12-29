-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_contact_erase_v1(p_workspace_id uuid, p_request_id uuid, p_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_digest text;
  v_done jsonb;
  v_id uuid;
begin
  perform public.customer_contacts_write_guard(p_workspace_id);
  v_digest := md5(p_workspace_id::text || '|' || coalesce(p_id::text, ''));
  v_done := public.request_begin(p_workspace_id, p_request_id, 'customer_contact_erase', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  if exists (select 1 from public.customer_contacts c where c.id = p_id and c.workspace_id = p_workspace_id) then
    perform public.rest_lets_person(p_workspace_id);
  end if;
  delete from public.customer_contacts where id = p_id and workspace_id = p_workspace_id returning id into v_id;
  if v_id is null then
    raise exception 'unknown contact' using errcode = 'DKQ06', detail = 'contact_id';
  end if;
  v_done := public.request_finish(p_workspace_id, p_request_id, 'customer_contact_erase', v_digest,
                                  jsonb_build_object('id', v_id, 'erased', true));
  perform set_config('deskilo.rest_lets', '', true);
  return v_done;
end;
$function$
