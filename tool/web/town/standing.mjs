// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Who stands where: the window of the owner of a business, inside that business.
import { enter, openAccount } from './setup.mjs';

/** The owner of the business of [plan], standing in it. */
export async function ownerOf(context, plan) {
  const person = await openAccount(context, plan.owner);
  if (person.inside !== plan.name) await enter(person, context, plan.name);
  return person;
}
