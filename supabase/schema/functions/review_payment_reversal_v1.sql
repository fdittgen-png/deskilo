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
  update public.payment_intents
     set reversal_reviewed_at = coalesce(reversal_reviewed_at, public.business_now(v_intent.workspace_id))
   where id = p_intent_id
  returning reversal_reviewed_at into v_intent.reversal_reviewed_at;
  return v_intent.reversal_reviewed_at;
end;
$function$
