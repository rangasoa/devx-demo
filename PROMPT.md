# Starter prompt

Paste this into Claude Code (or any agent) in the new public repo, after
checking in `infra/`, `.github/workflows/` and `README.md`.

---

```
This repo is a consuming-repo test for the Nexus DevX cost gate — a GitHub
Action that prices a Terraform plan and enforces cost guardrails on a PR.

The action lives in the PRIVATE repo optmin-ai/nexus-finops at
dev-platform/actions/cost-diff/. It loads its pricing library by a path
relative to its own github.action_path:
packages/sdk/src/nexus_sdk/{cost_diff,pricing_catalog}.py.

That relative-path resolution has NEVER been exercised from a consuming
repository. It is the single unknown blocking external adoption, and finding it
broken is a SUCCESS for this exercise, not a failure. Do not paper over it —
if it breaks, capture the exact error and the resolved paths.

My job for you:

1. Read README.md, then confirm the workflow and infra/main.tf are consistent
   with it. Fix any drift; do not restructure either file.

2. Verify `terraform init` + `terraform plan -refresh=false` in infra/ succeeds
   with NO cloud credentials and produces resource_changes in the JSON. If
   Terraform isn't installed locally, say so rather than guessing.

3. Tell me exactly which secrets/variables I must set before the first run, and
   confirm https://app.optmin.com/api/public/v1/devx/policy returns 401 (route
   present, key missing) rather than 404.

4. After I open a PR and the workflow runs, read the run log with `gh run view
   --log` and check ALL of these, reporting each pass/fail separately:
     - the action located its pricing library (no "Could not locate" error)
     - a comment was posted with a monthly dollar figure
     - aws_s3_bucket, aws_lambda_function and random_pet appear as UNPRICED
       WITH A STATED REASON — if any is costed at $0 that is a serious bug
     - the check's exit code matches the guardrail verdict
     - the API key does not appear anywhere in the log

5. Then have me push two empty commits and verify there is still exactly ONE
   PR comment, edited in place. Our own suite only simulates this.

Constraints:
- Do not commit secrets, tokens, or a .terraform/ directory.
- Do not run `terraform apply`. Ever. Plan only.
- Do not add max-* threshold inputs to the workflow — the guardrail is supposed
  to come from Nexus centrally. Proving that indirection works is part of the test.
- If something fails, report the actual error before proposing a fix. I would
  rather know the gate is broken than have it made to look green.
```

---

## Follow-up prompts

**If the library path fails:**
```
The action could not locate its pricing library. Print the resolved
github.action_path and the candidate paths it tried, confirm what the sparse
checkout actually placed on disk (`find .nexus -name "*.py"`), then tell me
whether the fix belongs in the action's _load_cost_diff() fallback chain or in
my workflow. I want the action fixed, not my workflow patched around it —
every future customer hits this same path.
```

**Once it's green, to test the guardrail boundary:**
```
Walk aws_instance.batch down through c5.2xlarge, c5.xlarge, t3.large, and for
each: push, wait for the check, and record the forecast figure and verdict.
I want to see the exact threshold where blocking flips to passing, and whether
the forecast figures move in proportion to instance size. A non-monotonic
result means the pricing catalog has a bad rate.
```

**To check the discount adjustment is real:**
```
Compare the forecast in the PR comment against the list-price total, and
cross-check the ratio against Nexus → DevX → Activity → (this run) → the
per-resource table. The 'Your rate' column should show the same factor the
comment implies. If the comment says "at your negotiated rates" but every
factor reads "—", the rate card matched nothing and the differentiator is inert.
```
