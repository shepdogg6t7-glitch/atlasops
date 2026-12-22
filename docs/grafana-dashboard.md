# Grafana Dashboard — AtlasOps

## Dashboard: API Request Rate, Errors, Latency (REL)

This dashboard displays the three golden signals for the AtlasOps API, scraped from the `/metrics` endpoint exposed by the FastAPI application.

### Panels

| Panel | Metric | Description |
|-------|--------|-------------|
| Request Rate | `rate(atlasops_http_requests_total[1m])` | Requests per second by endpoint and status |
| Error Rate | `rate(atlasops_http_requests_total{status=~"5.."}[1m])` | 5xx errors per second |
| Latency (p95) | `histogram_quantile(0.95, rate(atlasops_http_request_duration_seconds_bucket[1m]))` | 95th percentile request duration |
| Latency (p99) | `histogram_quantile(0.99, rate(atlasops_http_request_duration_seconds_bucket[1m]))` | 99th percentile request duration |
| Active Requests | `sum(rate(atlasops_http_requests_total[1m]))` | Total request throughput |

### Metrics Emitted

The API exposes these Prometheus metrics on `/metrics`:

- `atlasops_http_requests_total{method, endpoint, status}` — total requests, `endpoint` is the route template (e.g. `/projects/{project_id}/documents`), never a raw path with IDs (cardinality-safe)
- `atlasops_http_request_duration_seconds{method, endpoint}` — request duration histogram; exposes `_bucket`, `_sum`, `_count`

### Variables

- `instance` — API instance (e.g., `atlasops-api:8000`)
- `endpoint` — API path (e.g., `/health`, `/metrics`)
- `method` — HTTP method (GET, POST)

### SLO & Alert

**SLO:** 99.9% of API requests return a successful status (2xx) over a rolling 30-day window.

**Alert:** `HighErrorRate` — fires when the 5-minute error rate exceeds 0.1% of total requests for 2 consecutive evaluation periods.

Severity: warning → critical if sustained for 15 minutes.
