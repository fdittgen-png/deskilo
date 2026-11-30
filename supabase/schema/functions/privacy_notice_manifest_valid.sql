-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.privacy_notice_manifest_valid(p jsonb)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select jsonb_typeof(p) = 'object'
     -- No credential-shaped key anywhere: the notice is public.
     and p::text !~* '"[a-z_]*(secret|password|token|api_key|apikey|credential|private_key)[a-z_]*"\s*:'
     and coalesce(btrim(p->'controller'->>'name'), '') <> ''
     and coalesce(btrim(p->'controller'->>'contact'), '') <> ''
     and coalesce(btrim(p->>'rights_contact'), '') <> ''
     and (coalesce(btrim(p->>'retention'), '') <> '' or p ? 'retention_policy_id')
     and (not p ? 'retention_policy_id' or (jsonb_typeof(p->'retention_policy_id') = 'string'
          and (p->>'retention_policy_id') ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'))
     and jsonb_typeof(p->'recipients') = 'array'
     and not exists (
       select 1 from jsonb_array_elements(p->'recipients') r
        where coalesce(btrim(r->>'name'), '') = ''
           or coalesce(r->>'role', '') not in ('processor', 'sub_processor', 'independent_controller')
           or coalesce(btrim(r->>'purpose'), '') = ''
           or coalesce(r->>'legal_basis', '') not in ('contract', 'legal_obligation',
                'legitimate_interest', 'consent', 'vital_interest', 'public_task')
           or jsonb_typeof(r->'data_categories') is distinct from 'array'
           or coalesce(btrim(r->>'region'), '') = ''
           or coalesce(r->>'transfer_mechanism', '') not in ('none_needed', 'adequacy',
                'scc', 'other', 'unknown')
           or jsonb_typeof(r->'essential') is distinct from 'boolean');
$function$
