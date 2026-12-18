-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_deposit_reconcile_v1(p_workspace_id uuid, p_deposit_id uuid, p_outcome text, p_note text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_d public.session_deposits;
  v_me uuid;
begin
  if not public.has_permission(p_workspace_id, 'manageBilling') then
    perform public.refuse('DKO08', '{"reason": "not_allowed"}'::jsonb, 'late money is settled by whoever manages the billing');
  end if;
  select * into v_d from public.session_deposits d where d.workspace_id = p_workspace_id and d.id = p_deposit_id for update;
  if v_d.id is null or v_d.reconcile_state is null or p_outcome not in ('refunded', 'kept_as_credit')
     or char_length(btrim(coalesce(p_note, ''))) > 200 then
    perform public.refuse('DKO08', '{"reason": "not_allowed"}'::jsonb, 'no late money of this deposit to settle that way');
  end if;
  if v_d.reconcile_state = 'open' then
    select m.id into v_me from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid();
    update public.session_deposits
       set reconcile_state = p_outcome, reconciled_by = v_me, reconciled_at = now(), reconcile_note = nullif(btrim(p_note), '')
     where id = v_d.id
    returning * into v_d;
  end if;
  return jsonb_build_object('deposit_id', v_d.id, 'state', v_d.reconcile_state, 'late_minor', v_d.late_minor);
end;
$function$
