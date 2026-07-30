# Nexus cost gate — consuming-repo test

A minimal repo that consumes the Nexus DevX cost gate the way a **customer**
would. Its only job is to answer the one question our own test suite cannot:

> Does the action work when it is consumed from a different repository?

Everything else about this feature has been verified locally. This has not, and
it is the thing that blocks external adoption.

---

## Setup (~10 minutes)

### 1. Repository secrets

*Settings → Secrets and variables → Actions → Secrets*

| Secret | Value | Where it comes from |
|---|---|---|
| `NEXUS_API_KEY` | `nx_…` | Nexus → Settings → API keys → create |
| `NEXUS_ACTION_TOKEN` | `github_pat_…` | A PAT that can **read** `optmin-ai/nexus-finops`. Fine-grained: *Contents: Read-only* on that one repo. Classic: `repo` scope. |

`NEXUS_ACTION_TOKEN` exists only because the action lives in a private repo. Once
the action is published publicly, delete it and use
`uses: optmin-ai/nexus-cost-diff@v1` directly.

### 2. Repository variable

*Settings → Secrets and variables → Actions → Variables*

| Variable | Value |
|---|---|
| `NEXUS_API_URL` | `https://app.optmin.com` |

Verified reachable, and the public endpoints correctly return `401` without a key.

### 3. A guardrail in Nexus

Nexus → **DevX → Guardrails**. Start with:

| Field | Value |
|---|---|
| Enforcement | `blocking` (for this test — you *want* to see it fail) |
| Repo pattern | `*` or `your-org/your-repo` |
| Max monthly increase | `500` |
| Max per resource | `250` |

Without a guardrail the gate posts cost context and never fails, which is a
perfectly good first week in production — but proves less here.

---

## Running the test

```bash
git checkout -b test/cost-gate
# edit infra/main.tf — bump aws_instance.batch to c5.4xlarge if it isn't already
git commit -am "test: bump batch instance size"
git push -u origin test/cost-gate
gh pr create --fill
```

### What should happen

1. The workflow runs on the PR.
2. A comment appears headed **"Nexus FinOps — cost impact of this change"**.
3. It leads with a monthly figure, ~$1,067 at list or ~$976 at your rates.
4. `aws_s3_bucket`, `aws_lambda_function` and `random_pet` appear under
   **"3 change(s) we will not price"**, each with a reason. **They must not be
   costed at $0.**
5. The check goes **red** with the rule that fired and the resource responsible.
6. The run appears in Nexus → DevX → Activity, and clicking it shows the
   per-resource arithmetic.

### Then prove idempotency

Push two more empty commits:

```bash
git commit --allow-empty -m "test: second push" && git push
git commit --allow-empty -m "test: third push" && git push
```

**There must still be exactly ONE comment**, edited in place. Our suite asserts
this by simulation only; three real pushes is the actual proof. Three comments
means the marker-matching upsert is broken.

### Then prove it goes green

```bash
sed -i '' 's/c5.4xlarge/t3.small/' infra/main.tf
git commit -am "test: shrink the batch instance" && git push
```

The check should pass, and Nexus should now show a **verified reduction** for
this PR — the drop from the blocked forecast to the passing one. That is the
only number on the dashboard we let anyone call savings.

---

## If it fails

| Symptom | Cause | Fix |
|---|---|---|
| `Could not locate the Nexus cost-diff library` | The sparse checkout didn't pull `packages/sdk/src/nexus_sdk`, or `github.action_path` resolves somewhere unexpected | **This is the bug we came to find.** Workaround: add `NEXUS_COST_DIFF_LIB: ${{ github.workspace }}/.nexus/packages/sdk/src/nexus_sdk/cost_diff.py` to the step's `env:` |
| `Nexus API rejected the API key (HTTP 401)` | Key wrong, inactive, or from another org | Re-issue in Nexus → Settings → API keys |
| Comment says "Spend context unavailable" | Runner cannot reach `NEXUS_API_URL` | Check the variable; confirm the host is publicly reachable |
| Forecast says "at list price" not "your negotiated rates" | No rate card for the touched services | Expected if billing data isn't ingested, or if `list_cost` is 0 for them. Not an error |
| No comment, but the check ran | Missing `pull-requests: write` | Already set in the workflow; check org-level Actions permissions |
| Repo never appears in Nexus → DevX | The ledger POST failed (warning only, never fatal) | Check the run log for `::warning::Could not report the check run` |
| Every job fails in ~2s, "job was not started" | GitHub Actions billing/spending limit | Org **Billing & plans**. Nothing to do with this code |

---

## What this repo is not

Not a real deployment. `infra/main.tf` is never applied, uses mock credentials,
and `-refresh=false` means Terraform never contacts AWS. Nothing here can create
or cost anything.
