# DORA Metrics

DORA (DevOps Research and Assessment) metrics measure software delivery performance. The five key metrics are:

1. **Deployment Frequency** — How often an organization successfully releases to production.
2. **Lead Time for Changes** — Time from code commit to code successfully running in production.
3. **Change Failure Rate** — Percentage of deployments causing a failure in production.
4. **Mean Time to Restore (MTTR)** — Time to recover from a production failure.
5. **Availability** — Percentage of time the system is operational.

## Current Baseline

| Metric | Value | Source |
|--------|-------|--------|
| Deployment Frequency | Continuous (per merge to `main`) | GitHub Actions `test` + image publish workflow |
| Lead Time for Changes | ~14 merged PRs since Oct 22 (#18–#23, #25, #27–#33) | GitHub PR history |
| Change Failure Rate | 0% | No production incidents recorded |
| Mean Time to Restore | N/A | No production failures to restore from |
| Availability | N/A | Production not yet live (manual sync pending) |

## Measurement Notes

- Deployments are triggered by merging a PR to `main`; CI builds and publishes versioned container images to GHCR.
- Lead time is measured from PR open to PR merge.
- Change failure rate tracks production incidents caused by a deployment.
- MTTR tracks time from incident detection to resolution.
- Availability is measured once the production environment is deployed (see `docs/cicd-roadmap.md` M7).
