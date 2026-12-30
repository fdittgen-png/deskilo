-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.review_payment_reversal_v1(p_intent_id uuid)
 RETURNS timestamp with time zone
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_intent public.payment_intents;
begin
  select * into v_intent from public.payment_intents where id = p_intent_id;
  if v_intent.id is null then
    raise exception 'unknown payment' using errcode = '22023';
  end if;
  if not (v_intent.workspace_id in
          (select public.workspaces_permitting(array['viewFinances', 'issueInvoices']))) then
    raise exception 'not allowed to review the payments of this workspace' using errcode = '42501';
  end if;
  if v_intent.status <> 'reversed' then
    raise exception 'only a reversed payment is reviewed' using errcode = '22023';
  end if;
  -- the provider's reports take the same lock
  perform 1 from public.payment_intents where id = p_intent_id for update;
  insert into public.payment_adjustment_answers (workspace_id, adjustment_id, position, what, turns, said_by_member_id)
  select a.workspace_id, a.id, greatest(coalesce((select max(n.position) from public.payment_adjustment_answers n where n.adjustment_id = a.id), 0), 0) + 1,
         'earlier_app', a.turns, (select m.id from public.members m where m.workspace_id = a.workspace_id and m.user_id = auth.uid() and m.status = 'active')
    from public.payment_adjustments a
   where a.intent_id = p_intent_id and public.payment_adjustment_waits(a);
  update public.payment_intents
     set reversal_reviewed_at = coalesce(reversal_reviewed_at, public.business_now(v_intent.workspace_id))
   where id = p_intent_id
  returning reversal_reviewed_at into v_intent.reversal_reviewed_at;
  return v_intent.reversal_reviewed_at;
end;
$function$
