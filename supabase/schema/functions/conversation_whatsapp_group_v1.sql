-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.conversation_whatsapp_group_v1(p_conversation uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_talk public.conversations;
  v_tied public.workspace_whatsapp_groups;
  v_mine uuid[];
  v_manages boolean;
  v_choices jsonb := '[]'::jsonb;
  v_ties boolean := false;
begin
  perform public.mcp_require_native();
  select c.* into v_talk from public.conversations c
    join public.conversation_participants p on p.conversation_id = c.id and p.left_at is null
    join public.members m on m.id = p.member_id and m.user_id = auth.uid() and m.status = 'active'
   where c.id = p_conversation and c.kind = 'group';
  if v_talk.id is null or not public.feature_effective(v_talk.workspace_id, 'whatsappIntegration') then
    return jsonb_build_object('group', null, 'may_tie', false, 'tied', null, 'choices', '[]'::jsonb);
  end if;
  select g.* into v_tied from public.conversation_whatsapp_groups t join public.workspace_whatsapp_groups g on g.id = t.group_id
   where t.conversation_id = v_talk.id;
  v_mine := array(select g.id from public.whatsapp_group_mine(v_talk.workspace_id) g);
  if public.is_conversation_admin(v_talk.id) then
    v_manages := public.whatsapp_groups_managed(v_talk.workspace_id);
    select coalesce(jsonb_agg(jsonb_build_object('id', g.id, 'name', g.name) order by g.sort_order, g.name, g.id), '[]'::jsonb) into v_choices
      from public.workspace_whatsapp_groups g
     where g.workspace_id = v_talk.workspace_id and g.in_use and g.link <> '' and (v_manages or g.id = any (v_mine));
    -- tied to a group this person is not given: nothing to choose, as for somebody who has no group to choose from
    v_ties := case when v_tied.id is null then v_choices <> '[]'::jsonb else v_manages or v_tied.id = any (v_mine) end;
  end if;
  return jsonb_build_object(
    'group', case when v_tied.id = any (v_mine) then jsonb_build_object('id', v_tied.id, 'name', v_tied.name) end,
    'may_tie', v_ties,
    'tied', case when v_ties and v_tied.id is not null then jsonb_build_object('id', v_tied.id, 'name', v_tied.name, 'in_use', v_tied.in_use) end,
    'choices', case when v_ties then v_choices else '[]'::jsonb end);
end;
$function$
