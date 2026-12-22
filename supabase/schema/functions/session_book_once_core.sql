-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_book_once_core(p_workspace_id uuid, p_request_id uuid, p_session_id uuid, p_member_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_done jsonb;
  v_b public.session_bookings;
begin
  v_done := public.session_request_begin(p_workspace_id, p_request_id, 'book',
    md5(concat_ws('|', auth.uid(), p_session_id, p_member_id)));
  if v_done is not null then
    return v_done;
  end if;
  v_b := public.session_book_core(p_workspace_id, p_session_id, p_member_id, true,
                                   p_may_owe => public.session_desk_books(p_workspace_id, p_member_id));
  return public.session_request_end(p_workspace_id, p_request_id, jsonb_build_object('booking_id', v_b.id, 'state', v_b.state,
    'waiting_position', v_b.waiting_position, 'rule_version', v_b.rule_version, 'cancel_deadline', v_b.cancel_deadline,
    'paid_ref', v_b.paid_ref, 'replayed', false));
end;
$function$
