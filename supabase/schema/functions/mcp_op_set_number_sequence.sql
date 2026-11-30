-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_op_set_number_sequence(c mcp_call_context, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_refusal jsonb := public.mcp_setup_refusal(c.workspace_id, p_args, array['workspace_id', 'request_id', 'journal',
    'prefix', 'suffix', 'date_part', 'digits', 'reset', 'next_value']);
  v jsonb;
begin
  if v_refusal is not null then return v_refusal; end if;
  v := public.setup_numbering_plan(c.workspace_id, p_args);
  perform public.set_number_sequence(c.workspace_id, v->>'journal', v->'values'->>'prefix',
    v->'values'->>'suffix', v->'values'->>'date_part', (v->'values'->>'digits')::int,
    v->'values'->>'reset', (v->'values'->>'next_value')::bigint);
  return public.mcp_outcome('completed', jsonb_build_object('journal', v->>'journal', 'changes', v->'changes',
    'preview', public.preview_document_number(c.workspace_id, p_args->>'journal')));
end;
$function$
