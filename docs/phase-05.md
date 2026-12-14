# Phase 5 – Level 4: Registry Tier

**Objective**  
Deploy the private container image registry as independent images: Registry API (Go), PostgreSQL, Redis, background worker, and metrics exporter. Each service is its own image; scaling the API requires only adding more `registry-api` containers.

**Required Documents / Artifacts**
- `registry/api/main.go`, `registry/api/go.mod` — Go API source (reused, no changes)
- `registry/database/migrations/001_init_schema.sql`, `002_seed_data.sql` — schema (reused)
- `registry/compose/docker-compose.yml` — existing compose (reused for reference)
- `docs/Naming-Convention-Policy.md` — naming for registry services

**Independent Container Images**
| Image | Purpose | MagicDNS Name |
|-------|---------|---------------|
| `shadowweb/registry-api:latest` | Go registry API | `registry-api.ts.net` |
| `shadowweb/registry-postgres:latest` | PostgreSQL database | `registry-db.ts.net` |
| `shadowweb/registry-redis:latest` | Redis cache | `registry-cache.ts.net` |
| `shadowweb/registry-worker:latest` | Background jobs | `registry-worker.ts.net` |
| `shadowweb/registry-metrics:latest` | Metrics exporter | `registry-metrics.ts.net` |

**Deployment Steps (no code changes)**
1. Build each image from its existing source/config (Go API, Postgres image, Redis image, etc.).
2. Run each on `registry-net`.
3. Registry API connects to `registry-db.ts.net` and `registry-cache.ts.net` via MagicDNS.
4. Worker connects to `registry-api.ts.net` and `registry-db.ts.net`.

**Connections & Dependencies**
- Depends on: Phase 0 (registry-net network).
- Internal: registry-api → registry-db, registry-cache; worker → registry-api, registry-db.
- Consumed by: Registrar (Phase 6) for image storage/distribution.
- Independent of DNS tiers (root, resolver, TLD, SLD).

**Sleep Countermeasure Notes**
- Registry API + PostgreSQL on Oracle Cloud Always Free VM — no sleep (stateful, always-critical).
- Redis and worker can be on sleeping free tiers if acceptable for the use case.

**Free Tier Hosting Recommendation**
- **Oracle Cloud Always Free VM** — PostgreSQL + registry API + worker on the same VM.

---
