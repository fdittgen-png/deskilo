-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.client_record_hold_release_v1(p_workspace_id uuid, p_request_id uuid, p_hold_id uuid, p_reason text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := public.command_actor(p_workspace_id, 'administerClientRecords', 'clientRecords',
                                    'not allowed to hold the client records', 'the client records are off');
  v_digest text := md5(jsonb_build_array(p_hold_id, btrim(coalesce(p_reason, '')))::text);
  v_done jsonb;
begin
  v_done := public.request_begin(p_workspace_id, p_request_id, 'client_record_hold_release', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  if char_length(btrim(coalesce(p_reason, ''))) not between 1 and 500 then
    raise exception 'a hold is released with its reason' using errcode = 'DKX07', detail = 'hold_reason';
  end if;
  update public.client_record_holds
     set released_at = public.business_now(p_workspace_id), released_by_member_id = v_me, release_reason = btrim(p_reason)
   where id = p_hold_id and workspace_id = p_workspace_id and released_at is null;
  if not found then
    raise exception 'no such hold in place' using errcode = 'DKX07', detail = 'hold_unknown';
  end if;
  return public.request_finish(p_workspace_id, p_request_id, 'client_record_hold_release', v_digest,
                               jsonb_build_object('id', p_hold_id));
end;
$function$
