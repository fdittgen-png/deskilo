<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->
# An update that breaks

`scripts/broken_upgrade_check.sh` updates a server that has two businesses, their books, goods, a till day and 100,000 bookings, and
breaks the update on purpose. Everything in it is made up. What an operator does on such a day stands in
[Running a DesKilo instance](../guides/OPERATIONS.md#an-update-stops-or-the-server-is-lost-in-the-middle-of-one).

## What is done, and what has to hold

| Step | What has to hold |
|---|---|
| a backup of the server at version 1560, then a booking and a payment | the backup is whole |
| each of the next migrations is run with an error as its last statement | every row and every definition of the database is what it was before |
| at version 1572 the connection is cut while the migration has done all its work | the same; the server says version 1571, its books agree, and somebody books a seat |
| **going on**: the same migration again, then the next ones | the newest version, nothing lost |
| **the server is lost, the backup is there**: a new installation of version 1560, the backup, the update | the newest version; missing is exactly what came after the backup |
| **the server is lost, but could still be read after it stopped**: a backup of it, a new installation of version 1571, that backup, the rest of the update | the newest version, nothing lost |
| a backup of another version than the installation | refused, in words |

Each of the three ways has to end with the same definitions as an update that was never broken, with books that agree, every record in
its own business, and a profile for a new account. What is missing is counted record by record, with what stands in each.

A migration that keeps its first half when it breaks is put in as well. If the check does not find it, the check is red.

One thing does not come back when a migration breaks: the numbers it took from a counter of the database. The next row gets a higher
one. The check found it in the order of the tables of the export, where a gap means nothing.

## Measured on 1 January 2027, version 1584, on a machine of CI

| | |
|---|---|
| Migrations broken | 24 of 24, and one cut off; nothing of any of them stayed |
| Lost with the old backup | 2 bookings and 1 payment, with the 2 Events and 2 lines of history of the bookings, of 103,880 records |
| Lost with the backup of the stopped server | nothing |
| The backup | 1 s for 38 MB |
| A new installation of version 1560 | 24 s |
| The backup comes in | 6 s |
| The update to version 1584 | 2 s |
| **The way back, together** | **32 s** |

The target is at most one day of data lost, and the server back within one working day. The loss is what came after the last backup: with
one backup a day it is at most a day. The seconds are the work of the database alone.

**Not measured:** a server at Supabase. There each migration is a request of its own over the network, and a person makes the project,
copies the files, sets the secrets and the sign-in, and points the app at the new address. Those minutes are noted when a backup is
brought back once on a real project (#5875, step 3). Files, server functions and the jobs are not in this check.

## Run it

- In CI: `gh workflow run db-preview.yml --ref BRANCH -f race=broken_upgrade_check.sh`. It also runs every night, about three minutes.
- Beside a local server: `scripts/broken_upgrade_check.sh`. It works in databases of its own and removes them.
- `BREAK_AT=1580` stops at another migration, `BOOKINGS=500000` makes the server larger.

The night breaks the migrations up to the stop and the twelve newest. Those between were among the newest on an earlier night.
