-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.erase_my_membership(p_workspace_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me public.members;
begin
  v_me := public.my_erasable_member(p_workspace_id);
  -- a workspace may turn direct access off; its controllers never are.
  if not coalesce((public.setting_value_core(p_workspace_id, 'privacy.member_self_service') #>> '{}')::boolean, true)
     and not public.rights_controller(p_workspace_id) then
    raise exception 'privacy_self_service_off: file a rights request instead'
      using errcode = 'DKZ01';
  end if;
  if v_me.is_owner then
    raise exception 'an owner must hand the workspace over before leaving' using errcode = 'DKN01';
  end if;
  perform public.rest_lets_person(p_workspace_id);
  update public.reservations set status = 'cancelled'
   where member_id = v_me.id and status in ('reserved', 'checked_in');
  perform public.member_records_erase(p_workspace_id, v_me.id);
  -- the answers this member gave to the workspace's own
  -- questions. Every one is personal (`field_answer_is_personal`); only
  -- a documented retention hold keeps one, stamped with its basis and
  -- expiry. The junction first: its rows point at the values about to
  -- go.
  update public.workspace_field_values v
     set held_until = now() + make_interval(days => h.retain_days),
         hold_basis = h.basis
    from public.workspace_field_retention_holds h
   where h.definition_id = v.definition_id
     and h.workspace_id = v.workspace_id
     and v.member_id = any (public.member_records(v_me.id))
     and v.held_until is null;
  delete from public.workspace_field_value_options vo
   using public.workspace_field_values v
   where vo.value_id = v.id and v.member_id = any (public.member_records(v_me.id))
     and public.field_answer_is_personal(v.member_id)
     and v.held_until is null;
  delete from public.workspace_field_values v
   where v.member_id = any (public.member_records(v_me.id))
     and public.field_answer_is_personal(v.member_id)
     and v.held_until is null;
  -- nothing scheduled for an erased membership fires
  update public.member_term_changes
     set state = 'cancelled', reason = 'the membership was erased'
   where member_id = v_me.id and state in ('pending', 'scheduled');
  perform set_config('deskilo.term_change_applying', 'on', true);
  perform set_config('deskilo.member_erasure', 'on', true);
  update public.members set status = 'exited', is_admin = false
   where id = v_me.id;
  perform set_config('deskilo.term_change_applying', '', true);
  update public.billing_parties set archived_at = now(), revision = revision + 1
   where member_id = v_me.id and archived_at is null;
  perform public.billing_access_end_all(v_me.id, 'the membership was erased');
  -- Two businesses left at the same moment wait for each other here: the second one finds the first one left, and clears.
  perform 1 from public.profiles where id = v_me.user_id for update;
  if public.profile_needs(v_me.user_id, null) = '[]'::jsonb then
    update public.profiles
       set display_name = '', whatsapp = '', whatsapp_typed = '', status_text = '', address = '',
           vat_id = '', avatar_path = null,
           courtesy = '', first_name = '', last_name = '', company = '',
           street = '', postal_code = '', city = '', country_code = '', subdivision = '',
           phone = '', email = '', legal_id = ''
     where id = v_me.user_id;
    delete from public.profile_birthdays where user_id = v_me.user_id;
  end if;
  perform set_config('deskilo.rest_lets', '', true);
end;
$function$
