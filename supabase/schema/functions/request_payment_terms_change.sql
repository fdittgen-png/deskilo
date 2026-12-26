-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.request_payment_terms_change(p_member_id uuid, p_terms jsonb, p_reason text DEFAULT ''::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_member public.members;
  v_actor public.members;
  v_after jsonb;
  v_before jsonb;
  v_id uuid;
begin
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  select * into v_member from public.members where id = p_member_id;
  if v_member.id is null then raise exception 'member not found'; end if;
  select * into v_actor from public.members
   where workspace_id = v_member.workspace_id and user_id = auth.uid()
     and status = 'active';
  if v_actor.id is null then raise exception 'not an active member'; end if;
  if not public.has_permission(v_member.workspace_id, 'paymentTermsEdit') then
    raise exception 'payment conditions are changed by an authorised admin';
  end if;
  v_after := public.payment_terms_clean(p_terms);
  if v_after <> '{}'::jsonb then
    perform public.require_feature(v_member.workspace_id, 'memberPaymentTerms');
  end if;
  v_before := public.effective_payment_terms(p_member_id) - 'source';
  -- Supersede: one open request per member.
  update public.events set status = 'expired'
   where type = 'payment_terms_change' and status = 'pending'
     and subject_member_id = p_member_id;
  insert into public.events
    (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
  values (v_member.workspace_id, 'payment_terms_change', 'submitted',
          v_actor.id, p_member_id,
          jsonb_build_object('member_id', p_member_id, 'before', v_before,
                             'after', v_after, 'inherit', v_after = '{}'::jsonb,
                             'reason', left(coalesce(p_reason, ''), 300)),
          'pending')
  returning id into v_id;
  return v_id;
end;
$function$
