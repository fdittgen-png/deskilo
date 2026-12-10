# ADR 0055 — Public availability and comparable offers: the host answers, the searcher never guesses

**Status:** accepted · **Date:** 2026-12-10 · **Refs:** #2833, #2834, #2835, #3553, #3643, #2832, #2551, #2555, #1847

Extends the public-network protocol and the public document. Decision 2 of #2833 (11 November 2026) is binding here.

## Context

A person searching for a coworking space at a given time today sees published profiles and, since #3553, published
services with a price. Neither says whether a place is free at that time, and the prices cannot honestly be ranked:
two "EUR per day, tax included" offers may be a hot desk for members for four hours and a private room for eight.
#2833 asks for search that is aware of availability and comparison that is truthful. Its body forbids building the
availability read before its contract is written and reviewed. This ADR is that contract.

## Decision

### 1. The host is the only authority

Availability, the price for an interval, and every rule behind them (opening hours, blocks, limits, quotas,
eligibility) are answered by the business's own installation, at the moment of the question. The searcher never
infers a free place from opening hours, past bookings, a map pin or an earlier answer. A search reserves nothing,
writes nothing and holds nothing. The booking flow revalidates everything on the host when the person acts.

### 2. A capability the host advertises

`directory.availability.read`, version 1, is a capability in the descriptor (`network.descriptor.read`). A searcher
asks it only of a host that advertises it. A host that does not is shown as **unsupported**, never as unavailable.
Like every negotiated capability, it grants nothing: the host's grants and checks decide.

The read is anonymous, so it checks no caller. Owner's decision of 10 December 2026: the only SECURITY DEFINER
functions that `anon` may execute are the RPCs of operations that the public network catalogue marks both anonymous
and a read. Such a function writes no table but its own counter table. One rule holds this in all three guards:

- the definer lint (`test/lint/definer_caller_guard_test.dart`), which also keeps the next guard's list equal to the
  catalogue;
- the schema guarantee (`00_schema_guarantees`, test 3), which names the functions;
- the instance doctor, which takes them from the generated operations, names them in its finding ("other than the
  published anonymous reads: …") and raises its alarm for any other.

### 3. The question

Anonymous. Arguments, all required:

- the business's public key;
- the interval, `from` and `to` as ISO 8601 with an explicit offset. The host answers in its own time zone and
  names it.
- the resource type, an open string the host publishes (`desk`, `meeting_room`, `office`, `class`...). Not a closed
  list, so a studio's session (#3643) uses the same read.
- the party size, a positive integer.

Bounded: an interval of at most 31 days, starting no earlier than now. The host may answer `too_wide`. The limits are
the host's configuration, published in the descriptor, not constants of the protocol.

### 4. The answer

One status, never a mix:

- `available` — offers follow;
- `unavailable` — the host checked and nothing of that type fits;
- `unsupported` — the host does not answer this resource type, or this question;
- `too_wide` — the interval is outside the host's published bounds;
- `rate_limited` — the business was asked more often than its published reads per minute; `retry_after` says when to
  ask again (added with slice 3, #2833).

Always: `checked_at` and `expires_at` (the host's own clock), and the host's time zone.

Each offer carries the terms of decision 2: currency, amount in minor units, unit (`session` with the minutes it
covers, `day`, `month`), resource type, party size, eligibility (an open string the host names: `anyone`,
`members`...), tax treatment (`included`, `excluded`, `none`), mandatory fees in the same currency (0 when there are
none), certainty (`quoted` for this interval, or `indicative`), and `valid_until` for a quoted price. A count of
places left is optional and is a count the host chooses to publish, never a list of bookings.

### 5. What the searcher shows

Seven distinct outcomes, each with its own words:

- **available** with quoted offers;
- an **indicative** price;
- an **expired** quote (`valid_until` passed);
- **unsupported** (no capability, or this type not answered);
- **unreachable** (the host did not answer within the searcher's bound);
- **unavailable** (the host checked);
- **incomplete search** (some hosts did not answer).

"No results" and "incomplete" are never the same sentence.

Comparison follows decision 2 (`offer_comparison.dart`): offers stand side by side only under the full key. A
missing dimension shows the offer apart with its reason. Nothing is inferred from prose and no currency is
converted. Only a quoted, current, untied first offer is named cheapest.

### 6. Threats and their answers

- **Enumeration of a business's calendar.** The read answers one interval and one type with a status and offers,
  never bookings, names or seat ids. The host rate-limits per caller and per business (its configuration). The
  places-left count is optional.
- **Personal data.** None in the question, none in the answer. The searcher sends no identity. The read is
  anonymous, like the public document.
- **Stale truth.** `expires_at` is the host's. A cached answer past it is shown as expired, never as current.
- **One host failing.** Each host is asked with its own time bound. The search is cancellable and returns what came
  back, marked incomplete.
- **A host that lies.** Its answer is shown as its own (the source identity of #2551), with no platform endorsement.
  Verification is #2835's.
- **Price authority.** Final price, cancellation and payment stay with the host's booking flow. A search result is
  never a promise.

### 7. Who switches it on

Search and comparison are the person's, not a business's (decision 1 of #2834). They follow a platform-tier flag
read without any selected business, as the personal shell does (`personal_shell_providers.dart`). A business
controls only what it publishes and whether it answers the read.

## Consequences

- **Slice 1** (this ADR and `offer_comparison.dart` with its oracle tests) changes nothing a person sees.
- **Slice 2** publishes the missing terms as optional fields of #3553's service entry (resource type, party size,
  eligibility, fees, unit for a day or a month), not a second list. A service then compares when its host states
  them.
- **Slice 3** is the host's read (a migration: the first anonymous operation with parameters, executable by `anon`
  and `authenticated`, its descriptor restated in the same migration) and its pgTAP: supported, unsupported, too
  wide, rate-limited, no private data.
- **Slice 4** is the searcher (per-host bound, cancellable, incomplete), the seven outcomes in the UI, and the Demo:
  two comparable offers, one unsupported, one stale, open the host. The flag of §7, ARB ×5, the guide ×5.
- **Delivered with slice 4.** The search is offered under the installation's `availabilitySearch`, which its
  platform owner switches on under Profile → Platform tools → Features of this installation. Discover opens it on the
  businesses it lists. The search's page is `/discover-availability`.
- #3643's sessions reuse the read with their own resource type. #2834 ranks only what this contract returns.
