-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.instance_refused_statuses_settle_v1(p_messages uuid[], p_note text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_note text := regexp_replace(coalesce(p_note, ''), '^\s+|\s+$', '', 'g');
  v_settled int;
  v_memberships int;
begin
  perform public.instance_operator_require(true);
  if v_note = '' then
    perform public.refuse('DKN02', jsonb_build_object('reason', 'settle_note_missing'), 'a note is required');
  end if;
  if char_length(v_note) > 500 then
    perform public.refuse('DKN02', jsonb_build_object('reason', 'settle_note_too_long'), 'the note has at most 500 characters');
  end if;
  update public.identity_status_outbox o
     set handled_at = now(), handled_by = auth.uid(), handled_note = v_note -- real time: when the operator settled it
   where o.event_id = any(p_messages) and o.state = 'refused' and o.handled_at is null;
  get diagnostics v_settled = row_count;
  update public.membership_fact_state s
     set handled_at = now(), handled_by = auth.uid(), handled_note = v_note -- real time: when the operator settled it
   where s.refusal_id = any(p_messages) and s.handled_at is null;
  get diagnostics v_memberships = row_count;
  return jsonb_build_object('settled', v_settled + v_memberships);
end;
$function$
