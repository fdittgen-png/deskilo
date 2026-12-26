# ADR 0054 — A configuration proposal keeps what the owner meant: three states, the source of a choice, one order of preference

**Status:** accepted · **Date:** 2026-12-09 · **Refs:** #3701, #3700, #3703, #3704, #3705, #3713, #3706, #3707, #4168, ADR 0026, ADR 0047

## Context
A business is configured from several places: the setup questionnaire and its levels, a business kind's profile, a
workspace template, the settings screens and an assistant. Each of them writes the same feature switches and settings,
and none of them records why a value is what it is. A questionnaire prefill reads the switches back as answers, so
"VAT management is on" became "the business is registered for VAT". A kind's profile can switch a capability off that
another intention still needs. A choice stored before anyone asked where it came from cannot be told from a default.

This record fixes the words and the rules the configurator leaves (#3700: C2 to C6) implement. It changes no
behaviour. Where a thing below does not exist yet, it says so and names the leaf that builds it.

## Decision

### 1. Three states: stored, effective, ready
- **Stored** is what the business chose: the raw switches and parameter values. A child keeps its stored value while
  its parent is off and comes back with it, so "stored child on, stored parent off" is valid and stays valid.
- **Effective** is what is on: the stored switches resolved over the registry chain and the country's availability
  (`lib/features/workspace/domain/feature_resolution.dart`; on the server `feature_raw`, 0437, and
  `feature_effective`, 0227).
- **Ready** is whether what is on can be used: the readiness of ADR 0047.

ADR 0047's words map onto these: its **draft** is neither stored nor effective (unfinished answers); its **applied
configuration** is *stored*; it has no word for *effective*; its **readiness** is *ready*.

### 2. The source of a choice
Every answer and every level carries where it came from:

| Source | Meaning |
|---|---|
| **owner** | said by the owner (or a person who may configure) |
| **record** | established by a confirmed current record of the business (the VAT regime, the legal form) |
| **kind** | the default of a business kind's profile or a recipe (#3705) |
| **inferred** | assumed from evidence (a feature on, a connection, a device, history), or concluded by an assistant; shown as assumed, never stored as said |
| **undecided** | "not sure yet": asked, not answered |
| **earlier** | a configuration choice stored before sources existed, or an imported preference offered for review |

A **switch** has a source of its own, stored with the change (part 8): **by hand** (on Features, on the page of the public
profile or on that of the assistants), a **kind** with its version, the **setup in the app**, the **setup through an
assistant**, a **saved configuration** with its name and version, a **file**, the **creation** of the business, and a
**deployment** from the business's other side.

- An *earlier* choice is preserved and offered for confirmation. It is not certified as a business fact.
- An enabled feature is never a business fact.
- Imports never promote *inferred* or *undecided* to owner-confirmed. A *record* claim is resolved against the current
  target business, never taken from the file (C2, #3703).
- Confirmation is field-specific metadata, never inferred from a value: a person may deliberately confirm a value equal
  to its default, and `value == default` does not mean undecided.
- Historical use, a connection or a device is evidence of use, not a permanent request to keep future use enabled.

### 3. The order of preference of a proposal
1. hard rules (a need that must hold; a law of the country);
2. what the owner said, and *earlier* choices;
3. customised values;
4. the outcome asked for (a level, an addition, a recipe);
5. defaults, for what is undecided.

A lower source never overrides a higher one silently: it is shown as a conflict the owner settles. An explicit "off"
from the owner is a choice like any other and outranks every recipe.

### 4. The dependency rules
- The feature schema holds one optional parent per feature and no incompatibility (the manifest parts:
  `feature_manifest_early.dart`, `_mid`, `_late`, `_stock`, `_organisation`, `_shell`, with `feature_manifest_entry.dart`).
- Levels and additions have conjunctive declared needs (`setup_levels.dart`).
- A second parent, a pairwise incompatibility or alternative prerequisites are added only by the first concrete producer
  that needs them, with its resolver and its lint fixture in the same change, after a named bounded decision. They are
  not implemented to satisfy this record.
- **The stand-in feature of an addition** (the first alternative prerequisite, decided for the door tablet, #5331): an
  addition may name one `or_feature`, a feature that stands in for the level it `needs` while it is on after the
  change. Bounded: additions only (never a level or a feature), exactly one known feature (never a list, never a
  level, never nested), and the level stays the addition's need when the feature is off. The door tablet names
  `sessions`: the terminal checks people in to places or to sessions, so a studio without places is offered it. Its
  resolvers are the app's planner (`setup_level_change.dart`) and `setup_levels_plan`, which read the same catalogue
  entry; off wins when a level change switches the feature off, in both. The dependency lint accepts exactly this key.
- The resolver guarantees deterministic propagation and explicit conflicts. It does not promise the smallest repair:
  choosing a best configuration can be hard even with pairwise exclusions alone.
- This limits the **dependency schema** (the manifest, the `needs` of levels and additions, recipes). It does not limit
  questionnaire predicates ("recommend invoicing if either answer is yes" evaluates known answers) or typed parameters
  with several values.

### 5. Levels, additions, recipes
- A **level** is a true progression inside one process.
- An **addition** is an independent capability (#3704).
- A **recipe** is a named, versioned business intention made of levels, additions and defaults (#3705). Its
  **definition** travels in the workspace template (ADR 0026); its **application** in a business (which recipes are
  active, what each asks for, what the owner changed or refused) is stored with the business.

### 6. The proposal: one schema, one meaning on every surface
One versioned proposal schema (#3713) says, on every surface (app, web questionnaire, assistant): asked, added because
required, suggested, kept, in conflict, still to set up, consequences, and the exact changes. The same intent, starting
state, sources, catalogue version, jurisdiction and permissions give the same result. Wording, timestamps, identifiers
and facts only a live provider knows are outside that comparison, and a surface without live data says what it cannot
know.

### 7. Apply is one transaction
Applying a proposal changes everything it names inside the business in one transaction, checked against what the
proposal was computed on (the read-set of 0245), and is safe to repeat. Actions outside the database (a provider, a
device) are never part of it.

### 8. Requests are retained by source; counts are derived
- A request has a stable **source identity** (a recipe and its version, an answer, the owner), a **target** (a level,
  an addition, a parameter value) and a state (**active** or **refused**). One request per source and target; replaying
  it creates no second owner of a capability.
- Demand is recomputed from the surviving requests. No separately maintained counter is authority, and no stored flag
  is decremented when a recipe disappears. A count may be shown, as derived information.
- The *earlier* baseline keeps the stored on/off and parameter choices, dormant child choices included. Attaching or
  removing a recipe never silently reclassifies them as belonging to that recipe.
- The flags and parameter values stay the authoritative applied configuration (C4, #3705).

**The row of stage `flags`.** One inner function, `feature_flags_write` (1417), writes the switches of a business. In the same
transaction it leaves one row in `configuration_choice_events`: who, when, the source, and only the switches that changed, as
resolved. Where nothing changes there is no row (a kind says "no change" itself), and a refused change leaves neither a switch
nor a row that says "applied". The rows are a record: what is on is read from the switches, never worked out from the rows, and
a row that no longer matches its switch is not shown. An older app that writes the switches out of its setup calls
`set_feature_flags` and is recorded as "by hand": the server cannot know better. What was stored before has no row, and its source
stays unknown. An assistant's setup stores its levels as *inferred* and leaves the answers and their sources as they were.

### Five identities, kept apart
The catalogue or profile definition revision; the target's expected values and revisions (the read-set); the journey's
lock version; the file and catalogue format version; the request's idempotency key. A source's revision or digest maps
to the recipe version of C4; it does not require a second version column. The settings `origin`
(workspace / platform / default) keeps its meaning; the source of a choice is separate metadata.

### The v2.2 producer this rests on
`configuration_choice_events` (0835, #4168) records one row per stage of a business kind's confirmation: stage
(`kind`, `flags`), outcome (`applied`, `no_change`, `refused`), actor, time, the reviewed source
(`{source: 'business_kind', kind, profile_version, profile_digest?}`) and the raw values before and after. An applied
event is evidence only for what it applied: a refused flags stage (`kindSavedFlagsRefused`) never certifies feature
application, and an unknown legacy source stays unknown (*earlier*), never manufactured into owner confirmation.

## Where each concept lives today
| Concept | Files |
|---|---|
| levels and their needs | `lib/features/workspace/domain/setup_levels.dart`, `0761_levels_follow_country.sql` |
| answers, evidence, recommendation | `lib/features/workspace/domain/setup_recommendation.dart` |
| the stored journey (answers, levels, version) | `lib/features/workspace/domain/setup_journey.dart`, `0554_setup_journeys.sql` |
| the candidate a change is checked as | `lib/features/workspace/domain/setup_candidate.dart` |
| a kind's profile and its proposal | `lib/features/workspace/domain/business_kind_proposal.dart`, `lib/features/workspace/application/business_kind_commands.dart`, `0835_business_kind_stage_events.sql` |
| templates and their preview | `lib/features/workspace/domain/workspace_template.dart`, `lib/features/workspace/domain/template_preview.dart` |
| stored → effective | `lib/features/workspace/domain/feature_resolution.dart`, `0437_feature_unchosen_default.sql`, `0765_repeated_feature_write.sql` |
| what a feature offers on an installation | `lib/features/workspace/domain/feature_operation.dart` |
| the manifest and lifecycle | the `feature_manifest_*.dart` parts, `lib/features/workspace/domain/feature_lifecycle.dart`, `0776_organisations_registries.sql` |

What does not exist yet: answer and level sources (C2, #3703); additions (C3, #3704); recipes and requests (C4, #3705);
the proposal schema and its atomic apply (C5a, #3713; C5b, #3706); the dependency lint and transitions that keep intent
(C6, #3707).

## Consequences
- Each configurator leaf implements one part of this record and cites it; a leaf that needs a rule not written here
  adds it here first.
- A terminal readiness may be satisfied by a registered place or session consumer (#3635). That does not make
  appointments a higher cumulative level than classes, and it adds no general "either of" solver to the dependency
  schema: the door tablet's stand-in feature (§4) is the one bounded alternative.
  C6 validates only declarations that are implemented.
- The replay, removal and legacy-preservation fixtures named in #3705 and #3713 belong to those code leaves, not to this
  record.
