-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.whatsapp_handover_v1(p_kind text, p_conversation uuid, p_messages uuid[] DEFAULT NULL::uuid[])
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_pair record;
  v_mine text;
  v_theirs text;
  v_state text;
  v_shared boolean;
  v_open boolean;
  v_answer jsonb;
begin
  select * into v_pair from public.whatsapp_handover_pair(p_kind, p_conversation);
  select btrim(coalesce(p.whatsapp, '')) into v_mine from public.profiles p where p.id = auth.uid();
  -- One question for all: what the owner chose or shared, which a block answers with no. A missing number, a hidden one and a
  -- blocked person leave the same empty text here, and nothing after this line can tell them apart.
  v_theirs := coalesce((select btrim(p.whatsapp) from public.profiles p
                         where p.id = v_pair.other_user
                           and public.whatsapp_shown_to(p.id, auth.uid())), '');
  v_state := case
    when not v_pair.is_two then 'not_two'
    when v_pair.workspace_id is not null
         and not public.feature_effective(v_pair.workspace_id, 'whatsappIntegration') then 'off'
    when coalesce(v_mine, '') = '' then 'mine_missing'
    when v_theirs = '' then 'theirs_missing'
    else 'ready' end;
  v_shared := v_pair.other_user is not null and exists (
    select 1 from public.account_whatsapp_shares s where s.owner_id = auth.uid() and s.shared_with = v_pair.other_user);
  v_open := v_shared or (v_pair.other_user is not null
                         and public.account_field_reaches(auth.uid(), 'contact_channels', v_pair.other_user));
  v_answer := jsonb_build_object('state', v_state, 'number', case when v_state = 'ready' then v_theirs else '' end,
    'mine_shared', v_shared, 'mine_open', v_open,
    'asked', v_pair.other_user is not null and not v_open and v_state in ('ready', 'mine_missing', 'theirs_missing')
             and public.whatsapp_asked_lately(auth.uid(), v_pair.other_user, v_pair.other_member, true));
  if p_messages is null then return v_answer; end if;
  return v_answer || jsonb_build_object('messages', (
    select coalesce(jsonb_object_agg(x.id, x.src -> 'body'), '{}'::jsonb)
      from (select i.id, public.message_source(case p_kind when 'conversation' then 'member_note' else 'account_message' end,
                                               i.id) as src
              from (select distinct u.id from unnest(p_messages) u(id) limit 5) i) x
     where x.src ->> 'context_id' = p_conversation::text
       and not (x.src ->> 'no_forward')::boolean and not (x.src ->> 'is_notice')::boolean
       and (v_pair.workspace_id is null or public.feature_effective(v_pair.workspace_id, 'messageForwarding'))));
end;
$function$
