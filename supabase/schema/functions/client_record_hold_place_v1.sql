-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.client_record_hold_place_v1(p_workspace_id uuid, p_request_id uuid, p_record_id uuid, p_reason text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := public.command_actor(p_workspace_id, 'administerClientRecords', 'clientRecords',
                                    'not allowed to hold the client records', 'the client records are off');
  v_digest text := md5(jsonb_build_array(p_record_id, btrim(coalesce(p_reason, '')))::text);
  v_done jsonb;
  v_id uuid;
begin
  v_done := public.request_begin(p_workspace_id, p_request_id, 'client_record_hold_place', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  if p_record_id is not null
     and not exists (select 1 from public.client_records r where r.id = p_record_id and r.workspace_id = p_workspace_id) then
    raise exception 'not a client record of the business' using errcode = 'DKX07', detail = 'hold_class';
  end if;
  if char_length(btrim(coalesce(p_reason, ''))) not between 1 and 500 then
    raise exception 'a hold names its reason' using errcode = 'DKX07', detail = 'hold_reason';
  end if;
  if exists (select 1 from public.retention_holds h
              where h.workspace_id = p_workspace_id and h.released_at is null and h.doc_class = 'client_record'
                and h.client_record_id is not distinct from p_record_id) then
    raise exception 'this hold is already in place' using errcode = '23505';
  end if;
  insert into public.retention_holds (workspace_id, doc_class, client_record_id, reason, placed_by)
  values (p_workspace_id, 'client_record', p_record_id, btrim(p_reason), auth.uid())
  returning id into v_id;
  return public.request_finish(p_workspace_id, p_request_id, 'client_record_hold_place', v_digest,
                               jsonb_build_object('id', v_id));
end;
$function$
