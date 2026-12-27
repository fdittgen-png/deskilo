-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.check_standalone_payment_claim(p_workspace uuid, p_subject uuid, p_ids uuid[], p_currency text)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_bad text;
begin
  if coalesce(cardinality(p_ids), 0) = 0 then
    raise exception 'a payment of invoices names at least one invoice' using errcode = 'DKC01';
  end if;
  if exists (select 1 from unnest(p_ids) x
              where not exists (select 1 from public.invoices i
                                 where i.id = x and i.workspace_id = p_workspace
                                   and public.member_pays_for(p_subject, i.member_id))) then
    raise exception 'an invoice of this payment is not one of yours to pay' using errcode = 'DKC02';
  end if;
  select string_agg(i.number, ', ' order by i.number) into v_bad
    from public.invoices i where i.id = any (p_ids) and i.source <> 'standalone';
  if v_bad is not null then
    raise exception 'monthly and standalone invoices are paid separately: pay % with its month', v_bad
      using errcode = 'DKC16';
  end if;
  select string_agg(i.number || ' (' || i.currency || ')', ', ' order by i.number) into v_bad
    from public.invoices i
   where i.id = any (p_ids) and upper(i.currency) <> upper(p_currency);
  if v_bad is not null then
    raise exception 'a payment in % settles invoices in %: not %', p_currency, p_currency, v_bad
      using errcode = 'DKC11';
  end if;
  select string_agg(i.number, ', ' order by i.number) into v_bad
    from public.invoices i
   where i.id = any (p_ids) and public.invoice_match_blocker(i.id) is not null;
  if v_bad is not null then
    raise exception '% cannot take a payment now', v_bad using errcode = 'DKC05';
  end if;
  select string_agg(format('%s is already in %s', i.number, o.reason), '; ' order by i.number) into v_bad
    from public.open_claim_invoices(p_workspace) o
    join public.invoices i on i.id = o.invoice_id
   where o.invoice_id = any (p_ids);
  if v_bad is not null then
    raise exception '%', v_bad using errcode = 'DKC06';
  end if;
end;
$function$
