-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_op_set_payment_instructions(c mcp_call_context, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v jsonb;
  v_actor uuid;
  v_owner uuid;
  v_before text;
  v_after text;
begin
  begin
    perform public.mcp_setup_arguments(p_args, array['workspace_id', 'request_id',
      'iban', 'bic', 'bank_name', 'account_number', 'bank_code', 'qr_iban']);
  exception when sqlstate 'DKS01' then
    return public.mcp_outcome('denied', null, 'secret_in_app_only');
  end;
  if not public.has_permission(c.workspace_id, 'manageIntegrations') then
    return public.mcp_outcome('denied', null, 'forbidden');
  end if;
  if not public.feature_effective(c.workspace_id, 'moneyTab') then
    return public.mcp_outcome('denied', null, 'not_exposed');
  end if;
  v := public.payment_instructions_plan(c.workspace_id, p_args);
  if v->'changes' = '[]'::jsonb then
    raise exception 'the bank account changes nothing' using errcode = '22023';
  end if;
  select m.id into v_actor from public.members m
   where m.workspace_id = c.workspace_id and m.user_id = auth.uid() and m.status = 'active';
  select m.id into v_owner from public.members m
   where m.workspace_id = c.workspace_id and m.is_owner and m.status = 'active'
   order by m.joined_at, m.id limit 1;
  update public.workspaces w
     set payment_instructions = coalesce(w.payment_instructions, '{}'::jsonb)
       || (select jsonb_object_agg(ch->>'field', ch->'to') from jsonb_array_elements(v->'changes') ch)
   where w.id = c.workspace_id;
  select ch->>'from', ch->>'to' into v_before, v_after
    from jsonb_array_elements(v->'changes') ch where ch->>'field' = 'iban';
  insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
  values (c.workspace_id, 'payment_instructions_change', 'modified', v_actor, coalesce(v_owner, v_actor),
    jsonb_build_object(
      'fields', (select jsonb_agg(ch->>'field') from jsonb_array_elements(v->'changes') ch),
      'iban_before', right(replace(coalesce(v_before, ''), ' ', ''), 4),
      'iban_after', right(replace(coalesce(v_after, ''), ' ', ''), 4)),
    'applied');
  return public.mcp_outcome('completed', jsonb_build_object('changed', true));
end;
$function$
