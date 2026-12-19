-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.appointment_book_for_client_v1(p_workspace_id uuid, p_request_id uuid, p_service_id uuid, p_practitioner_id uuid, p_starts_at timestamp with time zone, p_member_id uuid DEFAULT NULL::uuid, p_client jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_done jsonb;
  v_any boolean;
  v_member uuid;
  v_answer jsonb;
begin
  if not public.feature_effective(p_workspace_id, 'sessionAppointments') or public.mcp_is_delegated() then
    perform public.refuse('DKN01', null, 'the appointments are off');
  end if;
  v_any := public.session_books_for_anyone(p_workspace_id);
  if not v_any and not public.has_permission(p_workspace_id, 'bookOwnAppointments') then
    perform public.refuse('DKN01', null, 'booking for a client is not allowed');
  end if;
  -- a holder of bookOwnAppointments alone books with the practitioner linked to them, and with no other
  if not v_any and not exists (
       select 1 from public.session_practitioners p
        where p.workspace_id = p_workspace_id and p.id = p_practitioner_id and p.retired_at is null
          and p.member_id = public.session_caller_member(p_workspace_id)) then
    perform public.refuse('DKO08', '{"reason": "own_only"}'::jsonb, 'only one''s own appointments are booked here');
  end if;
  if p_request_id is null then
    perform public.refuse('DKO08', '{"reason": "not_allowed"}'::jsonb, 'not allowed to book for this person');
  end if;
  v_done := public.session_request_begin(p_workspace_id, p_request_id, 'book_for_client',
    md5(concat_ws('|', auth.uid(), p_service_id, coalesce(p_practitioner_id::text, 'anyone'), p_starts_at,
                  coalesce(p_member_id::text, 'new'), p_client ->> 'first_name', p_client ->> 'last_name')));
  if v_done is not null then
    return v_done;
  end if;
  v_member := public.session_client_of(p_workspace_id, p_member_id, p_client);
  v_answer := public.appointment_book_core(p_workspace_id, md5(p_request_id::text || ':book')::uuid, p_service_id,
                                           p_practitioner_id, p_starts_at, v_member);
  return public.session_request_end(p_workspace_id, p_request_id, (v_answer - 'replayed') || jsonb_build_object(
    'member_id', v_member,
    'client', (select coalesce(nullif(public.account_display_name(m.user_id), ''), m.managed_name, '')
                 from public.members m where m.id = v_member),
    'replayed', false));
end;
$function$
