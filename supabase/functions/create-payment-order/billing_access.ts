// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4557 — an account pays the standalone invoices of a billing customer it holds a live billing access for (0910),
// read exactly as the database reads it (1042's billing_grant_live, 0911's my_finance_subjects): accepted by this
// account, not revoked, for the billing documents. The invitation code's expiry does not end an accepted access.
// deno-lint-ignore-file no-explicit-any

/** Whether [userId] holds a live billing access of [subjectId] in [workspaceId]. A read that fails is no access. */
export async function holdsBillingAccess(
  admin: any,
  workspaceId: string,
  subjectId: string,
  userId: string,
): Promise<boolean> {
  try {
    const { data, error } = await admin
      .from("billing_access_grants")
      .select("id")
      .eq("workspace_id", workspaceId)
      .eq("financial_subject_id", subjectId)
      .eq("principal_user_id", userId)
      .eq("purpose", "billing_documents")
      .is("revoked_at", null)
      .maybeSingle();
    return !error && data != null;
  } catch (_e) {
    // handled: an unreadable access is no access (fail closed); the caller refuses
    return false;
  }
}
