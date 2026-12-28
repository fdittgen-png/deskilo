-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.whatsapp_handover_note_v1(p_kind text, p_conversation uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_pair record;
  v_since timestamptz := now() - make_interval(mins => 10);
  v_seen boolean := false;
  v_note uuid;
begin
  select * into v_pair from public.whatsapp_handover_pair(p_kind, p_conversation);
  if public.whatsapp_handover_v1(p_kind, p_conversation) ->> 'state' <> 'ready' then
    raise exception 'whatsapp unavailable' using errcode = 'DKN03', detail = 'whatsapp_unavailable';
  end if;
  if v_pair.request_state <> 'accepted' then return false; end if;
  -- Two taps at once are one line.
  perform pg_advisory_xact_lock(hashtextextended('whatsapp_note:' || p_conversation::text || auth.uid()::text, 0));
  if p_kind = 'conversation' then
    if exists (select 1 from public.member_notes n
                where n.conversation_id = p_conversation and n.from_member_id = v_pair.my_member
                  and n.notice ->> 'kind' = 'whatsapp' and n.created_at > v_since) then
      return false;
    end if;
    -- Whether the other one had read everything: then the line leaves it so.
    select not exists (select 1 from public.member_notes n
                        where n.conversation_id = p_conversation and n.from_member_id <> p.member_id
                          and n.created_at > coalesce(p.last_read_at, '-infinity')) into v_seen
      from public.conversation_participants p
     where p.conversation_id = p_conversation and p.member_id = v_pair.other_member;
  elsif exists (select 1 from public.account_messages m
                 where m.conversation_id = p_conversation and m.author_id = auth.uid()
                   and m.notice ->> 'kind' = 'whatsapp' and m.created_at > v_since) then
    return false;
  end if;
  v_note := public.post_context_notice(p_kind, p_conversation,
    jsonb_build_object('kind', 'whatsapp', 'actor_name', public.account_display_name(auth.uid()), 'at', now()),
    'Went on in WhatsApp');
  if p_kind = 'account_conversation' then
    update public.account_messages set read_at = now() where id = v_note;
  elsif v_seen then
    update public.conversation_participants set last_read_at = now()
     where conversation_id = p_conversation and member_id = v_pair.other_member;
  end if;
  return true;
end;
$function$
