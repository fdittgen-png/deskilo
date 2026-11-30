-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.delete_book_account(p_workspace_id uuid, p_id uuid, p_expected_revision integer)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v public.book_accounts;
begin
  select * into v from public.book_accounts where id = p_id and workspace_id = p_workspace_id for update;
  if v.id is null then
    raise exception 'unknown account' using errcode = '42501';
  end if;
  perform public.book_write_gate(p_workspace_id, v.issuer_site_id);
  if coalesce(p_expected_revision, -1) <> v.revision then
    raise exception 'stale account' using errcode = '40001';
  end if;
  if exists (select 1 from public.book_mappings m where m.account_id = v.id) then
    raise exception 'a mapped account cannot be deleted' using errcode = '55006';
  end if;
  delete from public.book_accounts where id = v.id;
end;
$function$
