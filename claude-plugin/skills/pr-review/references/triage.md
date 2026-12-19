# Triage

Walk through every finding in scope with the user one at a time, in order Critical → Major → Minor.
The caller states which findings are in scope.

For each finding, the triage is **strictly binary** — the user must either accept or dismiss it,
no skip option:

1. Present its label and a brief summary.
2. Ask the user: accept (post as a change request) or dismiss?
3. Act on the answer:
   - **Accept:** The finding becomes a PR comment whose **complete first paragraph** reads exactly
     `This is change request [Xn].` — where `[Xn]` is the finding label. This is how Claude links
     reviewer comments to findings in future `followup` sessions. For `start` and `followup`, the
     user posts that comment manually; for `auto`, `post-change-requests` posts it. Add the label
     to the `changes_requested` flow sequence in the report's front matter and save the file
     (e.g. `changes_requested: [C1, M2]`).
   - **Dismiss:** Add the label to the `findings_dismissed` flow sequence in the report's front
     matter and save the file. Rewrite the dismissed finding's body to remove any suggested
     remediation or fix options, keeping only the description of the problem itself. The trimmed
     finding summary **remains in the report body** so that future `followup` sessions can use
     the label and summary to know NOT to re-surface it.
4. Move to the next finding without re-litigating decided ones.
