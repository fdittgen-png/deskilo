-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_loss_v2(p_workspace_id uuid, p_request_id uuid, p_lines jsonb, p_cause text, p_note text DEFAULT NULL::text, p_occurred_at timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_cause text := nullif(btrim(coalesce(p_cause, '')), '');
  v_note text := nullif(btrim(coalesce(p_note, '')), '');
begin
  perform public.stock_ops_actor(p_workspace_id);
  if v_cause is null then
    perform public.stock_config_refuse('cause', 'required');
  end if;
  if not public.stock_loss_cause_ok(v_cause) then
    perform public.stock_config_refuse('cause', 'malformed');
  end if;
  if char_length(v_note) > 500 then
    perform public.stock_config_refuse('note', 'too_long');
  end if;
  return public.stock_take_out(p_workspace_id, p_request_id, p_lines, 'loss', p_occurred_at,
    jsonb_strip_nulls(jsonb_build_object('loss_cause', v_cause, 'loss_note', v_note)));
end;
$function$
