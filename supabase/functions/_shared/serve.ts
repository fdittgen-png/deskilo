// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4412 -- the wrapper of a function's handler: an uncaught error becomes `fail`, one
// log line and the envelope, never a stack or a message in the answer.

import { fail } from "./respond.ts";
import { describeError, logLine, requestIdOf } from "./log.ts";

/** [handler] given the request and its id; whatever it throws is answered by [fail]. */
export function guard(
  fn: string,
  handler: (req: Request, requestId: string) => Promise<Response> | Response,
): (req: Request) => Promise<Response> {
  return async (req) => {
    const requestId = requestIdOf(req);
    try {
      return await handler(req, requestId);
    } catch (error) {
      return fail(error, { fn, requestId });
    }
  };
}

/** The one call of the service role that keeps a job's failure. */
export type JobDb = {
  rpc: (fn: string, args: Record<string, unknown>) => PromiseLike<{ error: unknown }>;
};

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

/** The number a failure is found by: the beginning of its request's id, or null when the id is no drawn one. */
export const failureNumber = (requestId: string): string | null =>
  UUID.test(requestId) ? requestId.slice(0, 8).toLowerCase() : null;

/** Says that the scheduler called for [job]; answers the request's id, for the log line that names the error. */
export type Began = (job: string) => string | undefined;

/** What a handler that is called without the envelope has: no job is noted. */
export const notScheduled: Began = () => undefined;

/** [guard] for a function that does the work of a scheduled job. Once it knows that the scheduler called, [handler]
 * names the job with `began`. An answer of 500 and above is then a failed run: one log line with the request id, and
 * the operator's page names the same number beside the job. Nothing of the error goes into the database. */
export function guardJob(
  fn: string,
  service: () => JobDb,
  handler: (req: Request, began: Began) => Promise<Response>,
): (req: Request) => Promise<Response> {
  return guard(fn, async (req, requestId) => {
    let job: string | undefined;
    let response: Response;
    try {
      response = await handler(req, (name) => {
        job = name;
        return requestId;
      });
    } catch (error) {
      response = fail(error, { fn, requestId });
    }
    if (job && response.status >= 500) {
      logLine("error", fn, "scheduled_job_failed", { job, status: response.status }, requestId);
      await keepFailure(fn, service, job, requestId);
    }
    return response;
  });
}

/** Keeps the failed run with the job. Where even that fails, the log line above is what there is. */
async function keepFailure(fn: string, service: () => JobDb, job: string, requestId: string) {
  try {
    const { error } = await service().rpc("scheduled_job_failed_v1", {
      p_job: job,
      p_number: failureNumber(requestId),
    });
    if (error) logLine("error", fn, "job_failure_not_kept", { job, error: describeError(error) }, requestId);
  } catch (error) {
    logLine("error", fn, "job_failure_not_kept", { job, error: describeError(error) }, requestId);
  }
}
