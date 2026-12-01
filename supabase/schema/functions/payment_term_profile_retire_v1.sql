-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.payment_term_profile_retire_v1(p_workspace_id uuid, p_request_id uuid, p_id uuid, p_retired boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_digest text;
  v_done jsonb;
  v_row public.payment_term_profiles;
  v_out jsonb;
begin
  perform public.command_actor(p_workspace_id, 'workspaceSettings', 'paymentTermProfiles', 'not allowed to maintain the payment terms', 'the payment-term profiles are off');
  v_digest := md5(p_workspace_id::text || '|' || coalesce(p_id::text, '') || '|' || coalesce(p_retired::text, ''));
  v_done := public.request_begin(p_workspace_id, p_request_id, 'payment_term_profile_retire', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  select * into v_row from public.payment_term_profiles where id = p_id and workspace_id = p_workspace_id for update;
  if v_row.id is null then
    raise exception 'payment_term_profile_unknown' using errcode = 'DKX03', detail = 'profile_unknown';
  end if;
  if coalesce(p_retired, true) and v_row.is_default then
    raise exception 'the default profile is not retired' using errcode = 'DKX03', detail = 'default_retired';
  end if;
  -- bringing one back must not meet another active profile of the same name
  if not coalesce(p_retired, true) and v_row.retired_at is not null and btrim(v_row.label) <> '' and exists (
       select 1 from public.payment_term_profiles p
        where p.workspace_id = p_workspace_id and p.retired_at is null and lower(btrim(p.label)) = lower(btrim(v_row.label))) then
    raise exception 'another active payment-term profile has this name' using errcode = 'DKX03', detail = 'label_taken';
  end if;
  update public.payment_term_profiles
     set retired_at = case when coalesce(p_retired, true) then coalesce(retired_at, now()) end
   where id = v_row.id returning * into v_row;
  v_out := jsonb_build_object('id', v_row.id, 'code', v_row.code, 'retired', v_row.retired_at is not null);
  return public.request_finish(p_workspace_id, p_request_id, 'payment_term_profile_retire', v_digest, v_out);
end;
$function$
