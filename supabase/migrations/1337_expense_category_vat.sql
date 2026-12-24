-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (two optional columns on the expense categories, and codes for three refusals of a draft; an app of the last release sends neither column, which leaves them as they are, and reads the same sentences)
--
-- What a supplier's bill typed by hand starts from, and a draft that can be opened again.
--   * expense_categories.vat_rate_percent and deductible_percent: the VAT rate a bill filed there usually has, and the share
--     of it the business usually deducts. Both optional; expense_category_save_v1 keeps and answers them, and a key that is
--     not sent leaves the value.
--   * save_purchase_draft_v1 over a draft: the days and the payer that are not sent stay what they were. The bank line the
--     draft was recorded from, its order and its evidence were never touched by an edit and are not now.
--
-- Refusals: DKG11 (a percent outside 0 to 100, or an unknown draft; the field named), DK409 (the draft was saved since it was
-- read), DKD01 (no longer a draft).

-- ── the usual VAT of a category ─────────────────────────────────────────────
-- audience: all row readers (whoever files under a category reads what it proposes)
alter table public.expense_categories
  add column vat_rate_percent numeric(7, 4) check (vat_rate_percent between 0 and 100),
  add column deductible_percent numeric(7, 4) check (deductible_percent between 0 and 100);

create or replace function public.expense_category_save_v1(p_workspace_id uuid, p_request_id uuid, p_category jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  v_row public.expense_categories;
  v_label text;
  v_order int;
  v_rate numeric;
  v_share numeric;
  v_key text;
  v_out jsonb;
begin
  v_me := public.command_actor(p_workspace_id, 'workspaceSettings', 'expenseCategories', 'not allowed to maintain the expense categories', 'the expense categories are off');
  if p_category is null or jsonb_typeof(p_category) <> 'object' then
    raise exception 'an expense category is an object' using errcode = 'DKX01', detail = 'category_malformed';
  end if;
  v_digest := md5(p_workspace_id::text || '|' || p_category::text);
  v_done := public.request_begin(p_workspace_id, p_request_id, 'expense_category_save', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  if nullif(p_category ->> 'id', '') is not null then
    select * into v_row from public.expense_categories where id = (p_category ->> 'id')::uuid and workspace_id = p_workspace_id for update;
    if v_row.id is null then
      raise exception 'expense_category_unknown' using errcode = 'DKX01', detail = 'expense_category_unknown';
    end if;
  end if;
  v_label := case when p_category ? 'label' then btrim(coalesce(p_category ->> 'label', '')) else coalesce(v_row.label, '') end;
  v_order := coalesce((p_category ->> 'sort_order')::int, v_row.sort_order, 1000);
  if char_length(v_label) > 80 then
    raise exception 'the name of an expense category is at most 80 characters' using errcode = 'DKX01', detail = 'label_too_long';
  end if;
  if v_label = '' and not coalesce(v_row.built_in, false) then
    raise exception 'an expense category has a name' using errcode = 'DKX01', detail = 'label_required';
  end if;
  if v_label <> '' and exists (
       select 1 from public.expense_categories c
        where c.workspace_id = p_workspace_id and c.retired_at is null and lower(btrim(c.label)) = lower(v_label)
          and c.id is distinct from v_row.id) then
    raise exception 'another active expense category has this name' using errcode = 'DKX01', detail = 'label_taken';
  end if;
  -- the usual VAT of what is filed here: each a percent or null; one that is not sent stays what it was
  foreach v_key in array array['vat_rate_percent', 'deductible_percent'] loop
    if coalesce(jsonb_typeof(p_category -> v_key), 'null') not in ('null', 'number') then
      perform public.refuse('DKG11', jsonb_build_object('field', v_key, 'reason', 'not_a_number'), 'the usual VAT of a category is a percent');
    end if;
    if (p_category ->> v_key)::numeric not between 0 and 100 then
      perform public.refuse('DKG11', jsonb_build_object('field', v_key, 'reason', 'out_of_range'), 'the usual VAT of a category lies between 0 and 100 percent');
    end if;
  end loop;
  v_rate := case when p_category ? 'vat_rate_percent' then (p_category ->> 'vat_rate_percent')::numeric else v_row.vat_rate_percent end;
  v_share := case when p_category ? 'deductible_percent' then (p_category ->> 'deductible_percent')::numeric else v_row.deductible_percent end;
  if v_row.id is null then
    insert into public.expense_categories (workspace_id, code, label, sort_order, vat_rate_percent, deductible_percent)
    values (p_workspace_id, 'c_' || replace(left(gen_random_uuid()::text, 8), '-', ''), v_label, v_order, v_rate, v_share)
    returning * into v_row;
  else
    update public.expense_categories set label = v_label, sort_order = v_order, vat_rate_percent = v_rate, deductible_percent = v_share
     where id = v_row.id returning * into v_row;
  end if;
  v_out := jsonb_build_object('id', v_row.id, 'code', v_row.code, 'label', v_row.label, 'sort_order', v_row.sort_order,
                              'built_in', v_row.built_in, 'retired', v_row.retired_at is not null,
                              'vat_rate_percent', v_row.vat_rate_percent, 'deductible_percent', v_row.deductible_percent);
  return public.request_finish(p_workspace_id, p_request_id, 'expense_category_save', v_digest, v_out);
end;
$function$;

-- ── a draft opened again ────────────────────────────────────────────────────
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text
language sql as $$
  select case when (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) = 1
              then replace(p_def, p_old, p_new) end;
$$;

do $patch$
declare
  v_new text;
begin
  v_new := pg_temp.anchor_replace(pg_get_functiondef('public.save_purchase_draft_v1(uuid, uuid, integer, jsonb)'::regprocedure),
    $a$    if coalesce(p_expected_revision, 0) <> 0 then raise exception 'stale revision'; end if;$a$,
    $b$    if coalesce(p_expected_revision, 0) <> 0 then
      raise exception 'stale revision' using errcode = 'DK409', detail = jsonb_build_object('revision', 0)::text;
    end if;$b$);
  v_new := pg_temp.anchor_replace(v_new,
    $a$    if v_doc.id is null then raise exception 'unknown purchase'; end if;$a$,
    $b$    if v_doc.id is null then
      perform public.refuse('DKG11', '{"field": "purchase", "reason": "unknown"}'::jsonb, 'unknown purchase');
    end if;$b$);
  v_new := pg_temp.anchor_replace(v_new,
    $a$    if v_doc.state <> 'draft' then raise exception 'only a draft can be edited'; end if;$a$,
    $b$    if v_doc.state <> 'draft' then
      perform public.refuse('DKD01', jsonb_build_object('state', v_doc.state), 'only a draft can be edited');
    end if;$b$);
  v_new := pg_temp.anchor_replace(v_new,
    $a$    if v_doc.revision <> coalesce(p_expected_revision, 0) then raise exception 'stale revision'; end if;$a$,
    $b$    if v_doc.revision <> coalesce(p_expected_revision, 0) then
      raise exception 'stale revision' using errcode = 'DK409', detail = jsonb_build_object('revision', v_doc.revision)::text;
    end if;$b$);
  -- what the form does not show it does not send: those stay
  v_new := pg_temp.anchor_replace(v_new,
    $a$        received_on = nullif(p_payload ->> 'received_on', '')::date,$a$,
    $b$        received_on = case when p_payload ? 'received_on' then nullif(p_payload ->> 'received_on', '')::date else received_on end,$b$);
  v_new := pg_temp.anchor_replace(v_new,
    $a$        service_from = nullif(p_payload ->> 'service_from', '')::date,$a$,
    $b$        service_from = case when p_payload ? 'service_from' then nullif(p_payload ->> 'service_from', '')::date else service_from end,$b$);
  v_new := pg_temp.anchor_replace(v_new,
    $a$        service_to = nullif(p_payload ->> 'service_to', '')::date,$a$,
    $b$        service_to = case when p_payload ? 'service_to' then nullif(p_payload ->> 'service_to', '')::date else service_to end,$b$);
  v_new := pg_temp.anchor_replace(v_new,
    $a$        payer_kind = v_payer, payer_member_id = v_payer_member,$a$,
    $b$        payer_kind = case when p_payload ? 'payer_kind' then v_payer else payer_kind end,
        payer_member_id = case when p_payload ? 'payer_kind' then v_payer_member else payer_member_id end,$b$);
  if v_new is null then
    raise exception 'save_purchase_draft_v1 is not the function this patch was written for' using errcode = 'P0001';
  end if;
  execute v_new;
end
$patch$;

select public.set_deskilo_schema_version(1337);
