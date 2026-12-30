-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_take_out(p_workspace_id uuid, p_request_id uuid, p_lines jsonb, p_reason text, p_occurred_at timestamp with time zone, p_facts jsonb DEFAULT '{}'::jsonb)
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
  v_loss uuid := public.stock_place(p_workspace_id, 'loss');
  v_lines jsonb;
begin
  if not public.feature_effective(p_workspace_id, 'stockTakeOut') then
    raise exception 'taking goods out is off in this business' using errcode = 'DKG01';
  end if;
  perform public.stock_command_args(p_request_id, p_lines);
  if v_at > public.business_now(p_workspace_id) + make_interval(mins => 5) then raise exception 'a command is not in the future' using errcode = 'DKG07'; end if;
  -- the facts are part of what was asked; without any the digest is the one it always was, so a request sent
  -- before this file answers the same after it
  v_digest := md5(p_reason || '|' || coalesce(p_occurred_at::text, '') || '|' || p_lines::text
                  || case when coalesce(p_facts, '{}'::jsonb) <> '{}'::jsonb then '|' || p_facts::text else '' end);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'stock_' || p_reason, v_digest);
  if v_done is not null then return v_done; end if;
  select jsonb_agg(l || jsonb_build_object('to', v_loss)) into v_lines from jsonb_array_elements(p_lines) l;
  return public.purchase_request_end(p_workspace_id, p_request_id, 'stock_' || p_reason, v_digest,
    jsonb_build_object('request_id', p_request_id, 'movements',
      public.stock_apply_lines(p_workspace_id, v_me, p_request_id, v_lines, p_reason, v_at, coalesce(p_facts, '{}'::jsonb), 'take_out')));
end;
$function$
