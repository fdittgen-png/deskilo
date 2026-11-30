-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (one guard function and six guard triggers; no column, no signature and no stored value changes)
--
-- #4539 -- a country, a currency and a language of the business's master data hold a value of their reference, whatever writes them.
--   * A business's country (workspaces.country_code) is a country a business is created in (the tax reference's `country` rows); the
--     country of a site, a supplier and a billing customer is a country an address may name (1031's `postal_country` rows), or none
--     where none is allowed today.
--   * A business's currency, a supplier's order currency, a bank account's currency and a supplier article's price currency are
--     currencies of currency_reference.
--   * A business's language (workspaces.default_locale) is a language the app ships documents in (document_language_supported, 0753),
--     or none.
--   * Checked when the value is set or changed: a value a row already holds stays. A value outside its reference is refused with DKX08
--     {"field": <column>, "reason": "country_unknown" | "currency_unknown" | "language_unknown"}, whatever the door (the command, the
--     configuration import, an assistant's operation, a direct write). A country is read whatever its case. A supplier article's price
--     currency keeps the code its command already gives, DKG11 {"field": "price_currency", "reason": "currency_unknown"}.
-- A refusal carries DKX08 (checked free in lib/core/codes/dk_code.dart; its words are the app's) (pgTAP 636, 637, 638).

-- ── whether [p_value] belongs to the reference [p_kind] ────────────────────────────────────────────────────
create or replace function public.master_reference_known(p_kind text, p_value text)
returns boolean language sql stable set search_path = public as $fn$
  select case p_kind
    when 'country' then exists (select 1 from public.tax_reference t where t.domain = 'country' and t.country = upper(p_value))
    when 'postal_country' then exists (select 1 from public.tax_reference t where t.domain = 'postal_country' and t.country = upper(p_value))
    when 'currency' then exists (select 1 from public.currency_reference c where c.code = p_value)
    when 'language' then public.document_language_supported(p_value)
    else false
  end
$fn$;
revoke execute on function public.master_reference_known(text, text) from public, anon, authenticated;

-- tg_argv: pairs of (column, kind) — kind 'country', 'postal_country', 'currency' or 'language'; a kind ending in '?' allows ''.
-- Checked when the column is set or changed; a value a row already holds stays.
create or replace function public.master_references_known()
returns trigger language plpgsql security definer set search_path = public as $fn$
declare
  v_new jsonb := to_jsonb(new);
  v_old jsonb := case when tg_op = 'UPDATE' then to_jsonb(old) end;
  v_i int := 0;
  v_col text;
  v_kind text;
  v_value text;
begin
  while v_i < tg_nargs loop
    v_col := tg_argv[v_i];
    v_kind := tg_argv[v_i + 1];
    v_i := v_i + 2;
    v_value := v_new ->> v_col;
    continue when v_value is null;
    continue when tg_op = 'UPDATE' and v_value is not distinct from v_old ->> v_col;
    continue when v_value = '' and right(v_kind, 1) = '?';
    if not public.master_reference_known(rtrim(v_kind, '?'), v_value) then
      -- a supplier article's price currency keeps the code its command gives (save_supplier_item_mapping_v1: DKG11)
      if tg_table_name = 'supplier_item_mappings' then
        perform public.stock_config_refuse(v_col, 'currency_unknown');
      end if;
      perform public.refuse('DKX08', jsonb_build_object('field', v_col, 'reason',
        case rtrim(v_kind, '?') when 'currency' then 'currency_unknown' when 'language' then 'language_unknown' else 'country_unknown' end),
        format('%s is not a value of its reference', v_col));
    end if;
  end loop;
  return new;
end;
$fn$;
revoke execute on function public.master_references_known() from public, anon, authenticated;

drop trigger if exists master_references_known on public.workspaces;
create trigger master_references_known before insert or update of country_code, currency_code, default_locale on public.workspaces
  for each row execute function public.master_references_known('country_code', 'country', 'currency_code', 'currency', 'default_locale', 'language?');
drop trigger if exists master_references_known on public.sites;
create trigger master_references_known before insert or update of country_code on public.sites
  for each row execute function public.master_references_known('country_code', 'postal_country?');
drop trigger if exists master_references_known on public.suppliers;
create trigger master_references_known before insert or update of country_code, order_currency on public.suppliers
  for each row execute function public.master_references_known('country_code', 'postal_country?', 'order_currency', 'currency');
drop trigger if exists master_references_known on public.billing_parties;
create trigger master_references_known before insert or update of country_code on public.billing_parties
  for each row execute function public.master_references_known('country_code', 'postal_country?');
drop trigger if exists master_references_known on public.bank_accounts;
create trigger master_references_known before insert or update of currency on public.bank_accounts
  for each row execute function public.master_references_known('currency', 'currency');
drop trigger if exists master_references_known on public.supplier_item_mappings;
create trigger master_references_known before insert or update of price_currency on public.supplier_item_mappings
  for each row execute function public.master_references_known('price_currency', 'currency');

select public.set_deskilo_schema_version(1041);
