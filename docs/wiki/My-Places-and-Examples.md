<div align="center">

**How Me lists a person's places, and how the example businesses come to stand below them.**

[Home](Home) &nbsp;·&nbsp; [Me space and organisations](Me-Space-and-Organisations) &nbsp;·&nbsp; **My places and examples** &nbsp;·&nbsp; [Architecture](Architecture) &nbsp;·&nbsp; [Technical reference](Technical-Reference)

</div>

**My places** in Me (`/me/spaces`) is one page made of several lists. Each list has its own source, and each answers a different question. The example businesses are the last one: they look like places, but they are nobody's.

## What stands on the page, from top to bottom

| On the page | Whose it is | Where it is read |
|---|---|---|
| **My places**: first the houses of each organisation, under its name and in its order, then the other places in the person's own order and groups | Businesses the person is a member of, asked to join, or has left, and those their account only names: a favourite, or one chosen for who sees a detail. One on another installation is listed too, and cannot be opened from here | `my_personal_workspace_refs_v1` says which businesses and in what standing. The person's own memberships (`myWorkspacesProvider`) say which of them can be opened. |
| **Places on other servers**, under the name of each server | The same, on every server this device is linked to | `linkedServerSpacesProvider`. Each server is asked over its own connection. One that does not answer stays on the page and says so. |
| **My visits** | Guest visits of the person, without a membership | `myGuestVisitsProvider` |
| **Example businesses** | Nobody's. Made-up businesses the operator shows to everybody | `look_scenarios_v1` |

Order, groups, favourites and what is folded away are kept on the device (`spacePrefsProvider`). Only favourites saved on the account travel with it.

The page is `lib/features/me/presentation/personal_spaces_view.dart`, and what it shows of the person's own places is worked out in `lib/features/me/application/personal_spaces_view.dart`.

## How an example differs from a place

An example opens like a place, and that is where the likeness ends.

| | A place | An example |
|---|---|---|
| Why it is there | The person has a membership or a request | The operator shows it on this server |
| How it opens | As the person, with their own rights | As its made-up owner, or as a member where the example has one. Where it has both, the person chooses whose eyes |
| What can be changed | What the person's rights allow | Nothing |
| Counted in "3 places", put into groups, offered for booking | Yes | No |
| Leaving it | The person goes back to Me | The same: a visit begun in Me leads back to **My places** |

The search of the page finds examples by their name too. When none of the person's own places has the name, the page still says so and offers **Look in Discover**, unless **My visits** stands there: the search does not narrow the guest visits. The views **Active**, **Requests and visits** and **Past** are about the person's own places, so they leave the examples out.

Where the examples cannot be read, or the server shows none, the group is not there. Nothing of the person's is missing then, so nothing is said.

## From a made-up business to an entry in Me

Nothing is shown until the operator shows it, business by business, under **Diagnostics › Businesses › Examples for visitors**:

1. **The business is a test business with invented people.** Every e-mail address in it ends in a name that is kept for examples, such as `.example`. The server refuses any other and names the place where it found it.
2. **A scenario names it.** That is a file with the country, the currency, the days, and what each business does in up to five languages.
3. **It is at rest**, so nobody writes in it any more.
4. **The operator shows it.** It opens once every business it deals with is shown as well, because an invoice would name the other one.

From then on it stands in two places: on the public page `/look` for people without an account, and in Me for everybody who is signed in to this server. Taking it away closes both at once. The steps with every button are in the [guide for operators](https://github.com/fdittgen-png/deskilo/blob/master/docs/guides/OPERATIONS.md#examples-for-visitors).

## What happens when somebody opens one

1. The app asks the server for a visit. The server counts it against the visits of the day, and the visit ends after the minutes set for it.
2. The app opens a second time **inside** the person's own, with its own connection, its own cache and its own settings (`lib/core/demo/look_workspace.dart`). Only the visit itself is kept outside (`lookVisitProvider`). The person stays signed in, and no call of the visit carries their sign-in.
3. Each call says at which business the visitor looks, and with whose eyes. The server answers it with the reading rules of that made-up person, inside a transaction that can only read. No rule is made weaker for visitors.
4. A line above every page says that this is an example, which day it stands on, and how to change the business, change the eyes, or leave.

**What stays apart.** These are the points a change in this area has to keep:

- **The address.** Pages of a visit have the same addresses as the person's own. The browser's history marks them, so **Back** after leaving opens **My places**, or the public page `/look` for somebody who is not signed in, and never the same page of the person's own business.
- **The end.** A visit whose time is over stays on the screen, over a reload too, until the person leaves it or starts again.
- **What the app keeps for the open business.** Its time zone, working hours, currency and own words are put back when a visit is left.
- **Error reports and form timings** of a visit are not sent as the person's.
- **Language and theme** are taken over from the person's own app when the visit begins. What is changed inside goes with the visit.

## Where it is tested

| What | Test |
|---|---|
| The entries in Me: their place, the search, a refused visit, five languages on a narrow telephone | `test/features/me/me_example_places_test.dart` |
| The list is read with the person's own sign-in | `test/core/looking_around/look_places_test.dart` |
| A visit begins, changes business, ends and is left | `test/core/looking_around/look_workspace_test.dart`, `look_visit_test.dart` |
| **Back** after a visit | `test/app/visit_history_test.dart` |
| What the server lets a visitor read, and that nothing can be written | the database test `looking_around` in `supabase/tests/database` |

Where it was decided: [#5760](https://github.com/fdittgen-png/deskilo/issues/5760).
