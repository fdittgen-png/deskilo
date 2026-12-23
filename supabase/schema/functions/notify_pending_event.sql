-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.notify_pending_event()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_kind text;
  v_cfg public.push_config;
begin
  if new.status = 'pending'
     and (tg_op = 'INSERT' or old.status <> 'pending') then
    v_kind := 'pending_request';
  elsif new.type = 'reservation' and new.action = 'cancelled'
     and new.actor_member_id <> new.subject_member_id
     and (tg_op = 'INSERT'
          or old.actor_member_id = old.subject_member_id) then
    v_kind := 'reservation_cancelled';
  -- the desk changed the booking: only such a change carries where and when it stood before under this actor
  elsif new.type = 'reservation' and new.action = 'modified' and new.payload ? 'moved_from'
     and new.actor_member_id <> new.subject_member_id
     and (tg_op = 'INSERT' or old.actor_member_id = old.subject_member_id) then
    v_kind := 'reservation_changed';
  end if;
  if v_kind is not null then
    select * into v_cfg from public.push_config where id;
    if v_cfg.functions_url is not null then
      begin
        perform net.http_post(
          url := v_cfg.functions_url || '/send-push',
          headers := public.push_delivery_headers(v_cfg.anon_key),
          body := jsonb_build_object('event_id', new.id),
          timeout_milliseconds := 5000
        );
      exception when undefined_function or invalid_schema_name or raise_exception or invalid_parameter_value then
        null;  -- best-effort: push must never fail the event
      end;
    end if;
  end if;
  return new;
end;
$function$
