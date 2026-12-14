# Phase 6 – Level 5: Registrar & Certificate Authority Tier

**Objective**  
Deploy the domain registrar (web UI, REST API, worker) and private certificate authority (root CA, intermediate CA, issuer, ACME server) as independent images. Each component scales and updates independently.

**Required Documents / Artifacts**
- `registrar/api/main.go`, `registrar/api/go.mod` — Go API source (reused)
- Existing registrar compose/web UI files (reused)
- CA configuration files (root CA, intermediate CA, issuer) — new or existing
- `docs/Naming-Convention-Policy.md` — naming for registrar and CA services

**Independent Container Images**
| Image | Purpose | MagicDNS Name |
|-------|---------|---------------|
| `shadowweb/registrar-web-ui:latest` | Registrar web UI | `registrar-ui.ts.net` |
| `shadowweb/registrar-api:latest` | Registrar REST API | `registrar-api.ts.net` |
| `shadowweb/registrar-worker:latest` | Registrar background jobs | `registrar-worker.ts.net` |
| `shadowweb/ca-root:latest` | Offline root CA | `ca-root.ts.net` |
| `shadowweb/ca-intermediate:latest` | Intermediate CA | `ca-intermediate.ts.net` |
| `shadowweb/ca-issuer:latest` | Certificate issuer | `ca-issuer.ts.net` |
| `shadowweb/ca-acme:latest` | ACME server (future) | `ca-acme.ts.net` |

**Deployment Steps (no code changes)**
1. Build each image from existing source/config.
2. Run registrar services on `hosting-net`; CA services on a segregated network.
3. Registrar API connects to `registry-api.ts.net` (Phase 5) for image lookups.
4. CA issuer signs certificates; ACME server (future) automates issuance.

**Connections & Dependencies**
- Depends on: Phase 5 (registry API for image storage), Phase 0 (networks).
- Registrar web UI may be exposed publicly via Tailscale Funnel (`registrar-ui.tailnet.ts.net`).
- CA root is air-gapped (no network connection); intermediate CA and issuer on mesh.

**Sleep Countermeasure Notes**
- Registrar API + worker on Oracle Cloud Always Free VM — no sleep.
- Registrar web UI can be on Render free tier (tolerates cold start; public-facing).
- CA root CA should be offline/air-gapped; not a container that needs sleep countermeasures.

**Free Tier Hosting Recommendation**
- Registrar API/worker: **Oracle Cloud Always Free VM**.
- Registrar web UI: **Render free** (public-facing, tolerates sleep).

---
