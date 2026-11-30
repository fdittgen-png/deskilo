-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.request_payment_term_profile_change(p_member_id uuid, p_profile_id uuid, p_reason text DEFAULT ''::text)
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
  select * into v_member from public.members where id = p_member_id;
  if v_member.id is null then
    raise exception 'member_unknown' using errcode = 'DKX03', detail = 'member_unknown';
  end if;
  -- who asks: an active member with paymentTermsEdit, where the profiles are on (DKN01 otherwise)
  perform public.command_actor(v_member.workspace_id, 'paymentTermsEdit', 'paymentTermProfiles',
    'payment conditions are changed by an authorised admin', 'the payment-term profiles are off');
  select * into v_actor from public.members where workspace_id = v_member.workspace_id and user_id = auth.uid() and status = 'active';
  if p_profile_id is not null then
    v_after := public.payment_term_profile(v_member.workspace_id, p_profile_id);
    if v_after is null or (v_after ->> 'retired')::boolean then
      raise exception 'payment_term_profile_unknown' using errcode = 'DKX03', detail = 'profile_unknown';
    end if;
  end if;
  v_before := case when v_member.payment_term_profile_id is null then null
                   else public.payment_term_profile(v_member.workspace_id, v_member.payment_term_profile_id) end;
  update public.events set status = 'expired' where type = 'payment_terms_change' and status = 'pending' and subject_member_id = p_member_id;
  insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
  values (v_member.workspace_id, 'payment_terms_change', 'submitted', v_actor.id, p_member_id,
          jsonb_build_object('member_id', p_member_id, 'part', 'profile',
            'profile_before', v_before ->> 'id', 'profile_before_label', coalesce(nullif(v_before ->> 'label', ''), v_before ->> 'code'),
            'profile_after', p_profile_id, 'profile_after_label', coalesce(nullif(v_after ->> 'label', ''), v_after ->> 'code'),
            'inherit', p_profile_id is null, 'reason', left(coalesce(p_reason, ''), 300)), 'pending')
  returning id into v_id;
  return v_id;
end;
$function$
