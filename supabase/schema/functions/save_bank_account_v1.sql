-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.save_bank_account_v1(p_workspace_id uuid, p_id uuid, p_name text, p_iban text, p_identifiers text[], p_aliases text[], p_currency text, p_book_account_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := public.bank_import_actor(p_workspace_id, 'issueInvoices');
  v_row public.bank_accounts;
  v_ids text[] := array(select distinct left(btrim(x), 64) from unnest(coalesce(p_identifiers, '{}')) x where btrim(x) <> '');
  v_aliases text[] := array(select distinct left(btrim(x), 64) from unnest(coalesce(p_aliases, '{}')) x where btrim(x) <> '');
  v_taken text;
  v_attached integer;
begin
  if char_length(btrim(coalesce(p_name, ''))) not between 1 and 64 then
    raise exception 'a bank account needs a name of 1 to 64 characters' using errcode = 'DKL02', detail = '{"reason": "name"}';
  end if;
  if public.bank_account_key(p_iban) !~ '^([A-Z]{2}[0-9]{2}[A-Z0-9]{11,30})?$' then
    raise exception 'this is not an IBAN' using errcode = 'DKL02', detail = '{"reason": "iban"}';
  end if;
  if coalesce(p_currency, '') !~ '^[A-Z]{3}$' then
    raise exception 'a bank account needs its currency' using errcode = 'DKL02', detail = '{"reason": "currency"}';
  end if;
  if cardinality(v_ids) > 10 or cardinality(v_aliases) > 20 then
    raise exception 'too many identifiers or aliases' using errcode = 'DKL02', detail = '{"reason": "aliases"}';
  end if;
  if p_book_account_id is not null and not exists (
       select 1 from public.book_accounts b
        where b.id = p_book_account_id and b.workspace_id = p_workspace_id and b.account_type = 'asset' and b.is_posting) then
    raise exception 'the ledger account is not a posting asset account of this business' using errcode = 'DKL02',
      detail = '{"reason": "book_account"}';
  end if;
  if p_id is null then
    insert into public.bank_accounts (workspace_id, name, iban, identifiers, aliases, currency, book_account_id, created_by_member_id)
    values (p_workspace_id, btrim(p_name), public.bank_account_key(p_iban), v_ids, v_aliases, p_currency, p_book_account_id, v_me)
    returning * into v_row;
  else
    select * into v_row from public.bank_accounts where id = p_id and workspace_id = p_workspace_id for update;
    if v_row.id is null then
      raise exception 'no such bank account in this business' using errcode = 'DKL02', detail = '{"reason": "account"}';
    end if;
    if v_row.currency <> p_currency and exists (select 1 from public.bank_statements s where s.bank_account_id = p_id) then
      raise exception 'the account''s statements are in %: its currency stays', v_row.currency using errcode = 'DKL02',
        detail = '{"reason": "currency"}';
    end if;
    update public.bank_accounts
       set name = btrim(p_name), iban = public.bank_account_key(p_iban), identifiers = v_ids, aliases = v_aliases,
           currency = p_currency, book_account_id = p_book_account_id
     where id = p_id
    returning * into v_row;
  end if;
  select k into v_taken from unnest(public.bank_account_keys(v_row)) k
   where exists (select 1 from public.bank_accounts o
                  where o.workspace_id = p_workspace_id and o.id <> v_row.id and not o.archived
                    and k = any (public.bank_account_keys(o)))
   limit 1;
  if v_taken is not null then
    raise exception 'another bank account of this business is known by %', v_taken using errcode = 'DKL02',
      detail = jsonb_build_object('reason', 'taken', 'name', v_taken)::text;
  end if;
  v_attached := public.bank_statements_attach(p_workspace_id);
  return jsonb_build_object('id', v_row.id, 'attached', v_attached);
exception when unique_violation then
  raise exception 'another bank account of this business has this name' using errcode = 'DKL02', detail = '{"reason": "taken"}';
end;
$function$
