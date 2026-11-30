-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.setup_invitation_plan(p_workspace_id uuid, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_first text := btrim(coalesce(p_args->>'first_name', ''));
  v_last text := btrim(coalesce(p_args->>'last_name', ''));
begin
  if length(v_first) > 120 or length(v_last) > 120 or (v_first || v_last) ~ '[\r\n]' then
    raise exception 'a name is one line of at most 120 characters' using errcode = '22023';
  end if;
  if v_first = '' and v_last = '' then
    raise exception 'an invitation names a person: give a first or a last name' using errcode = '22023';
  end if;
  if exists (select 1 from public.invitations i
              where i.workspace_id = p_workspace_id and i.redeemed_at is null and not i.is_admin
                and lower(i.invited_first_name) = lower(v_first) and lower(i.invited_last_name) = lower(v_last)) then
    raise exception 'an invitation for this person is already open' using errcode = '22023';
  end if;
  return jsonb_build_object(
    'first_name', v_first, 'last_name', v_last,
    'changes', jsonb_build_array(jsonb_build_object('field', 'invitee', 'from', null,
                                                    'to', btrim(v_first || ' ' || v_last))),
    'revision', md5((select count(*) from public.invitations i
                      where i.workspace_id = p_workspace_id and i.redeemed_at is null)::text));
end;
$function$
