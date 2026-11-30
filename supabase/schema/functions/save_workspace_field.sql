-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.save_workspace_field(p_workspace_id uuid, p_key text, p_type text, p_labels jsonb, p_required boolean DEFAULT NULL::boolean, p_personal_data boolean DEFAULT NULL::boolean, p_visibility text DEFAULT NULL::text, p_contexts text[] DEFAULT NULL::text[], p_group_key text DEFAULT NULL::text, p_sort_order integer DEFAULT NULL::integer, p_validation jsonb DEFAULT NULL::jsonb, p_active boolean DEFAULT NULL::boolean, p_options jsonb DEFAULT NULL::jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_id uuid;
begin
  -- Its own guard, not only its callees'. A definer a client can call
  -- checks for itself: delegating the question to two other definers
  -- makes this one correct today and one refactor away from being a way
  -- in. It is the same refusal, in the same words.
  if auth.uid() is null or not public.is_owner_of(p_workspace_id) then
    raise exception 'only an owner defines the questions of a workspace';
  end if;

  v_id := public.set_workspace_field(p_workspace_id, p_key, p_type, p_labels,
    p_required, p_personal_data, p_visibility, p_contexts, p_group_key,
    p_sort_order, p_validation, p_active);
  -- null means "this question has no choices", which is not the same as
  -- `[]` — an empty array asks for every existing choice to be removed,
  -- and `set_workspace_field_options` refuses that when somebody has
  -- already chosen one.
  if p_options is not null then
    perform public.set_workspace_field_options(v_id, p_options);
  end if;
  return v_id;
end $function$
