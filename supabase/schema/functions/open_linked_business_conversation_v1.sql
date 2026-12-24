-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.open_linked_business_conversation_v1(p_link_id uuid, p_body text, p_expected_account uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := auth.uid();
  v_to uuid;
  v_a uuid;
  v_b uuid;
begin
  perform public.mcp_require_native();
  select m.user_id into v_to from public.business_link_in_use(p_link_id) u
    left join public.members m on m.id = u.decided_by and m.workspace_id = u.target_workspace_id and m.status = 'active';
  if v_to is null then
    raise exception 'nobody of the linked business to write to' using errcode = 'DKU04';
  end if;
  if v_to <> v_me and public.account_audience_of(v_to, 'reachability') is distinct from 'nobody' then
    -- an accepted conversation that stands already is what makes the message no request; a refusal below undoes it
    v_a := least(v_me, v_to);
    v_b := greatest(v_me, v_to);
    perform pg_advisory_xact_lock(hashtextextended(v_a::text || v_b::text, 1791));
    insert into public.account_conversations (user_a, user_b, request_state) values (v_a, v_b, 'accepted')
    on conflict (user_a, user_b) do nothing;
  end if;
  return public.send_account_message(v_to, p_body, p_expected_account);
end;
$function$
