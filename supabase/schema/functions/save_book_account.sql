-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.save_book_account(p_workspace_id uuid, p_issuer_site_id uuid, p_id uuid, p_code text, p_name text, p_account_type text, p_is_posting boolean, p_origin text, p_expected_revision integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v public.book_accounts;
begin
  perform public.book_write_gate(p_workspace_id, p_issuer_site_id);
  if p_code is null or p_code !~ '^[0-9A-Za-z][0-9A-Za-z._-]{0,19}$' then
    raise exception 'an account code is 1 to 20 letters, digits, dots, dashes or underscores'
      using errcode = '22023';
  end if;
  if p_name is null or char_length(btrim(p_name)) not between 1 and 120 then
    raise exception 'an account has a name' using errcode = '22023';
  end if;
  if p_account_type is null or p_account_type not in ('asset', 'liability', 'equity', 'income', 'expense') then
    raise exception 'unknown account type' using errcode = '22023';
  end if;
  if p_origin is null or p_origin not in ('manual', 'suggested') then
    raise exception 'unknown account origin' using errcode = '22023';
  end if;
  if p_id is null then
    if coalesce(p_expected_revision, -1) <> 0 then
      raise exception 'stale account' using errcode = '40001';
    end if;
    insert into public.book_accounts (workspace_id, issuer_site_id, code, name, account_type, is_posting, origin)
    values (p_workspace_id, p_issuer_site_id, p_code, btrim(p_name), p_account_type, coalesce(p_is_posting, true), p_origin)
    returning * into v;
  else
    select * into v from public.book_accounts
     where id = p_id and workspace_id = p_workspace_id and issuer_site_id = p_issuer_site_id
     for update;
    if v.id is null then raise exception 'unknown account' using errcode = '42501'; end if;
    if coalesce(p_expected_revision, -1) <> v.revision then
      raise exception 'stale account: someone saved it since you read it' using errcode = '40001';
    end if;
    if exists (select 1 from public.book_mappings m where m.account_id = v.id)
       and (v.code <> p_code or v.account_type <> p_account_type
            or v.is_posting <> coalesce(p_is_posting, true)) then
      raise exception 'a mapped account keeps its code, type and posting flag; add a new account instead'
        using errcode = '55006';
    end if;
    update public.book_accounts
       set code = p_code, name = btrim(p_name), account_type = p_account_type,
           is_posting = coalesce(p_is_posting, true), revision = v.revision + 1
     where id = v.id
     returning * into v;
  end if;
  return jsonb_build_object(
    'id', v.id, 'workspace_id', v.workspace_id, 'issuer_site_id', v.issuer_site_id,
    'code', v.code, 'name', v.name, 'account_type', v.account_type,
    'is_posting', v.is_posting, 'origin', v.origin, 'revision', v.revision);
end;
$function$
