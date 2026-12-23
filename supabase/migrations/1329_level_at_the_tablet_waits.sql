-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (kiosk_act keeps its arguments and answers one field more, "pending", for a level that waits. An app of the last release
--  does not read it: it shows its receipt, and the level waits on the server all the same.)
--
-- A whole level booked at the tablet waits for the same decision as one booked in the app.
--   * Where the business has a validation rule for whole spaces, the event of such a booking is a pending
--     space_reservation: the level is held, and a refusal cancels the booking (respond_to_event).
--   * The answer says "pending": true then, and has no such field otherwise.
--   * A check-in of a booking that exists already and a seat never wait.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public, anon;

do $patch$
declare v_def text;
begin
  v_def := pg_get_functiondef('public.kiosk_act(uuid, text, text, uuid, timestamptz, timestamptz, uuid)'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def,
    $o$    perform public.assert_member_quota(v_subject.id, v_starts);
    return jsonb_build_object('action', p_action, 'reservation_id', v_id);
$o$,
    $n$    perform public.assert_member_quota(v_subject.id, v_starts);
    -- as in create_reservation: a whole space waits for a decision where the business has a rule for it
    if exists (
      select 1 from public.validation_policies vp
      where vp.workspace_id = p_workspace_id
        and vp.event_type = 'space_reservation'
    ) then
      update public.events
        set status = 'pending', type = 'space_reservation'
        where reservation_id = v_id and action = 'created';
      return jsonb_build_object('action', p_action, 'reservation_id', v_id, 'pending', true);
    end if;
    return jsonb_build_object('action', p_action, 'reservation_id', v_id);
$n$);
  if v_def is null then
    raise exception 'an anchor of kiosk_act is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;
revoke execute on function public.kiosk_act(uuid, text, text, uuid, timestamptz, timestamptz, uuid) from public, anon;

select public.set_deskilo_schema_version(1329);
