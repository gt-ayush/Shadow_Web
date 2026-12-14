# Phase 7 – Levels 7-8: Web Hosting & Mail Tier

**Objective**  
Deploy web hosting (reverse proxy, app runtime, static hosting, metrics) and mail infrastructure (SMTP, IMAP, spam filter, metrics) as independent images. Each service scales independently; adding a new web app requires only one new container image.

**Required Documents / Artifacts**
- Existing hosting config (nginx, app runtime) — reused
- Existing mail config (SMTP, IMAP, spam filter) — reused
- `docs/Naming-Convention-Policy.md` — naming for hosting and mail services

**Independent Container Images**
| Image | Purpose | MagicDNS Name |
|-------|---------|---------------|
| `shadowweb/web-reverse-proxy:latest` | Nginx reverse proxy | `proxy.ts.net` |
| `shadowweb/web-app-runtime:latest` | Application runtime | `app-runtime.ts.net` |
| `shadowweb/web-static:latest` | Static hosting | `static.ts.net` |
| `shadowweb/web-metrics:latest` | Hosting metrics | `web-metrics.ts.net` |
| `shadowweb/mail-smtp:latest` | SMTP server | `smtp.ts.net` |
| `shadowweb/mail-imap:latest` | IMAP server | `imap.ts.net` |
| `shadowweb/mail-spam:latest` | Spam filter | `spam-filter.ts.net` |
| `shadowweb/mail-metrics:latest` | Mail metrics | `mail-metrics.ts.net` |

**Deployment Steps (no code changes)**
1. Build each image from existing config (nginx configs, app Dockerfiles, mail configs).
2. Run web services on `hosting-net`; mail services on `hosting-net` or segregated mail network.
3. Reverse proxy routes to `app-runtime.ts.net` and `static.ts.net` via MagicDNS.
4. SMTP/IMAP connect to spam filter via MagicDNS.

**Connections & Dependencies**
- Depends on: Phase 0 (hosting-net network), Phase 5/6 (registry for container images).
- Reverse proxy → app runtime → static hosting (internal chain).
- Mail: SMTP → IMAP → spam filter (internal chain).
- Web UI may be exposed publicly via Tailscale Funnel.

**Sleep Countermeasure Notes**
- Reverse proxy + app runtime on Oracle Cloud Always Free VM — no sleep (public-facing, always-on).
- Static hosting and metrics can be on sleeping free tiers if acceptable.

**Free Tier Hosting Recommendation**
- Reverse proxy + app runtime: **Oracle Cloud Always Free VM**.
- Static hosting: **Render free** or **Vercel free** (sleep-tolerant).

---
