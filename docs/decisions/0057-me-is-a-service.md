# ADR 0057 — Me is a service: one contract, two doors, certified apps

**Status:** accepted · **Date:** 2026-12-24 · **Replaces:** ADR 0038 point 2 (`my_items`) and part 4 of docs/design/ME_SPACE.md · **Keeps:** ADR 0038 points 1, 3, 4, 5, ADR 0055, the decisions of #2413

## Context
The pages of the Me space lead to about 300 functions and tables of the server and work with the objects of a business. Other
apps are to use the same data with the person's consent. A token of the sign-in server opens everything a person has.

## Decision
1. Everything Me reads and does is an operation of `contracts/me/operations.txt`. Me calls `me-api` and nothing else. Outside
   stay what comes before Me (signing in, the entry with its privacy notice), what belongs to the whole app (the settings and
   the id of the installation), the public network, and paying online, which has a service of its own.
2. The own app comes with the person's session; `me-api` passes it on and holds no rule and no credential for it.
3. An app of somebody else is certified, is on the signed list, signs each request, and acts through `me_app_call_v1`
   within what the person allowed. Only the service credential may call that function.
4. A rule stands once: a core with the person as an argument, used by both doors.
5. Each installation answers for itself. The app asks each one and says which did not answer.
6. Work content stays with the business: apps get its time and the business's name.

## Consequences
A change of the database no longer reaches Me. A new operation needs a row, a consumer and a test. The operator pays
one function call for each request. The signing keys of the certifier are kept outside GitHub.
