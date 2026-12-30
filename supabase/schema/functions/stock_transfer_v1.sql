-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_transfer_v1(p_workspace_id uuid, p_request_id uuid, p_lines jsonb, p_occurred_at timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := public.stock_ops_actor(p_workspace_id);
  v_digest text;
  v_done jsonb;
  v_at timestamptz := coalesce(p_occurred_at, public.business_now(p_workspace_id));
begin
  perform public.stock_command_args(p_request_id, p_lines);
  if v_at > public.business_now(p_workspace_id) + interval '5 minutes' then raise exception 'a command is not in the future' using errcode = 'DKG07'; end if;
  v_digest := md5('transfer|' || coalesce(p_occurred_at::text, '') || '|' || p_lines::text);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'stock_transfer', v_digest);
  if v_done is not null then return v_done; end if;
  return public.purchase_request_end(p_workspace_id, p_request_id, 'stock_transfer', v_digest,
    jsonb_build_object('request_id', p_request_id, 'movements',
      public.stock_apply_lines(p_workspace_id, v_me, p_request_id, p_lines, 'transfer', v_at, '{}'::jsonb, 'transfer_one')));
end;
$function$
