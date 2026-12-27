-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.whatsapp_handover_v1(p_kind text, p_conversation uuid)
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
begin
  select * into v_pair from public.whatsapp_handover_pair(p_kind, p_conversation);
  select btrim(coalesce(p.whatsapp, '')) into v_mine from public.profiles p where p.id = auth.uid();
  -- One question for all: the choice of the owner, which a block answers with no. A missing number, a hidden one and a blocked
  -- person leave the same empty text here, and nothing after this line can tell them apart.
  v_theirs := coalesce((select btrim(p.whatsapp) from public.profiles p
                         where p.id = v_pair.other_user
                           and public.community_field_shown(p.id, 'contact_channels', auth.uid())), '');
  v_state := case
    when not v_pair.is_two then 'not_two'
    when v_pair.workspace_id is not null
         and not public.feature_effective(v_pair.workspace_id, 'whatsappIntegration') then 'off'
    when coalesce(v_mine, '') = '' then 'mine_missing'
    when v_theirs = '' then 'theirs_missing'
    else 'ready' end;
  return jsonb_build_object('state', v_state, 'number', case when v_state = 'ready' then v_theirs else '' end);
end;
$function$
