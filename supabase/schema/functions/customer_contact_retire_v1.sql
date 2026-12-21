-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_contact_retire_v1(p_workspace_id uuid, p_request_id uuid, p_id uuid, p_retired boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_digest text;
  v_done jsonb;
  v_row public.customer_contacts;
begin
  perform public.customer_contacts_write_guard(p_workspace_id);
  v_digest := md5(p_workspace_id::text || '|' || coalesce(p_id::text, '') || '|' || coalesce(p_retired::text, ''));
  v_done := public.request_begin(p_workspace_id, p_request_id, 'customer_contact_retire', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  select * into v_row from public.customer_contacts where id = p_id and workspace_id = p_workspace_id for update;
  if v_row.id is null then
    raise exception 'unknown contact' using errcode = 'DKQ06', detail = 'contact_id';
  end if;
  update public.customer_contacts
     set retired_at = case when coalesce(p_retired, true) then coalesce(retired_at, now()) end,
         preferred = case when coalesce(p_retired, true) then false else preferred end,
         revision = revision + 1
   where id = v_row.id returning * into v_row;
  return public.request_finish(p_workspace_id, p_request_id, 'customer_contact_retire', v_digest,
                               public.customer_contact_json(v_row));
end;
$function$
