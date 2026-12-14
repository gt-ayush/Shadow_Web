# Phase 8 – Level 9: Monitoring & Observability Tier

**Objective**  
Deploy Prometheus, Grafana, Loki, and Alertmanager as independent images. Monitoring observes all other tiers across the Tailscale mesh, including sleep/cold-start events on free-tier containers.

**Required Documents / Artifacts**
- Prometheus config (`prometheus.yml`) — scrape targets across all MagicDNS names
- Grafana dashboards — new or existing
- Loki config — log collection from all containers
- Alertmanager config — alert routing

**Independent Container Images**
| Image | Purpose | MagicDNS Name |
|-------|---------|---------------|
| `shadowweb/monitoring-prometheus:latest` | Metrics collection | `prometheus.ts.net` |
| `shadowweb/monitoring-grafana:latest` | Dashboards | `grafana.ts.net` |
| `shadowweb/monitoring-loki:latest` | Log aggregation | `loki.ts.net` |
| `shadowweb/monitoring-alertmanager:latest` | Alert routing | `alertmanager.ts.net` |

**Deployment Steps (no code changes)**
1. Build each image from existing config.
2. Run all on `dns-net` or a dedicated `monitoring-net`.
3. Prometheus scrape targets: `root-a.ts.net`, `resolver-01.ts.net`, `registry-api.ts.net`, `proxy.ts.net`, `smtp.ts.net`, etc. (all via MagicDNS).
4. Grafana connects to `prometheus.ts.net` and `loki.ts.net`.

**Connections & Dependencies**
- Depends on: Phase 0 (network), all other phases (targets to scrape).
- No other phase depends on monitoring — it is purely observational.
- Independent of DNS, registry, registrar, CA, hosting, mail.

**Sleep Countermeasure Notes**
- Prometheus + Grafana on Oracle Cloud Always Free VM — no sleep (must always observe).
- If monitoring sleeps, you lose visibility into when other containers sleep/wake.

**Free Tier Hosting Recommendation**
- **Oracle Cloud Always Free VM** — monitoring is always-critical; do not place on sleeping free tiers.

---
