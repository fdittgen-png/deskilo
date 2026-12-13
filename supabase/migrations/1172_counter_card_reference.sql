-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one new function, one unique index, one anchored patch; no row changes)
--
-- #4896 -- a card payment's reference is short enough to key in on the payment terminal. The server made it `dk-` and the
-- 39 characters of the request id; it now makes six characters from an alphabet without the ones that read alike (no 0,
-- O, 1, I or L), unique among the card tenders of the business, drawn again on a clash, and stores it as the tender's
-- provider key: the card panel, the waiting text, Receipts and the reconciliation read that same key. References made
-- before keep their long form and stay unique (each named its own request id).

-- ── 1. one reference per card tender of a business ───────────────────────
create unique index counter_tenders_card_key_once on public.counter_tenders (workspace_id, provider_key)
  where kind = 'card' and provider_key is not null;

-- ── 2. the short reference ──────────────────────────────────────────────
-- six symbols of 31 (about 887 million), drawn from the system's random source; a clash with a reference the business
-- already holds draws again, and the unique index above guards the rest
create or replace function public.counter_tender_key(p_workspace_id uuid)
returns text language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_alphabet constant text := 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
  v_bytes bytea;
  v_key text;
begin
  for v_try in 1 .. 20 loop
    v_bytes := extensions.gen_random_bytes(6);
    v_key := '';
    for i in 0 .. 5 loop
      v_key := v_key || substr(v_alphabet, 1 + get_byte(v_bytes, i) % length(v_alphabet), 1);
    end loop;
    if not exists (select 1 from public.counter_tenders t
                    where t.workspace_id = p_workspace_id and t.kind = 'card' and t.provider_key = v_key) then
      return v_key;
    end if;
  end loop;
  raise exception 'no free card reference was found' using errcode = 'DKL11', detail = 'reference_exhausted';
end
$fn$;
revoke execute on function public.counter_tender_key(uuid) from public, anon, authenticated;

-- ── 3. the card tender takes it ─────────────────────────────────────────
do $patch$
declare v_def text; v_new text;
begin
  v_def := pg_get_functiondef('public.counter_tender_request_v1(uuid, uuid, uuid, text, bigint)'::regprocedure);
  v_new := replace(v_def, $o$'requested', 'dk-' || p_request_id::text, p_request_id$o$,
                          $n$'requested', public.counter_tender_key(p_workspace_id), p_request_id$n$);
  if v_new = v_def then
    raise exception '1172: counter_tender_request_v1 reference anchor not found' using errcode = 'P0001';
  end if;
  execute v_new;
end
$patch$;

select public.set_deskilo_schema_version(1172);
