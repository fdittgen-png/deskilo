-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.vat_declaration_take_till_v1(p_declaration_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  d public.vat_declarations;
begin
  select * into d from public.vat_declarations x where x.id = p_declaration_id for update;
  if d.id is null or auth.uid() is null or public.mcp_is_delegated() or not exists (
       select 1 from public.members m where m.workspace_id = d.workspace_id and m.user_id = auth.uid() and m.status = 'active'
          and (m.is_owner or coalesce(m.co_owner, 'none') = 'active')) then
    raise exception 'only the owner changes what the next VAT return corrects' using errcode = 'DKN01';
  end if;
  if not d.till_left_out then return false; end if;
  update public.vat_declarations set till_left_out = false where id = d.id;
  return true;
end;
$function$
