# Phase 3 – Level 2: TLD Authoritative Tier

**Objective**  
Deploy 6 independent CoreDNS container images, one per custom TLD (.x, .web, .shop, .cloud, .mail, .dev). Each TLD is its own image; adding a new TLD (e.g. .blog) requires only one new image — zero changes to existing TLD containers.

**Required Documents / Artifacts**
- `dns/tld/tld-*/compose.yaml` — existing compose files (reused)
- `dns/tld/tld-*/Corefile`, `dns/tld/tld-*/zone/db.*` — zone files (reused)
- `docs/Naming-Convention-Policy.md` — naming for TLD instances and zone delegations

**Independent Container Images**
| Image | TLD | MagicDNS Name | Static IP |
|-------|-----|---------------|-----------|
| `shadowweb/coredns-tld-x:latest` | .x | `tld-x-01.ts.net` | 10.89.10.20 |
| `shadowweb/coredns-tld-web:latest` | .web | `tld-web-01.ts.net` | 10.89.10.30 |
| `shadowweb/coredns-tld-shop:latest` | .shop | `tld-shop-01.ts.net` | 10.89.10.40 |
| `shadowweb/coredns-tld-cloud:latest` | .cloud | `tld-cloud-01.ts.net` | 10.89.10.50 |
| `shadowweb/coredns-tld-mail:latest` | .mail | `tld-mail-01.ts.net` | 10.89.10.60 |
| `shadowweb/coredns-tld-dev:latest` | .dev | `tld-dev-01.ts.net` | 10.89.10.70 |

**Deployment Steps (no code changes)**
1. Build each image from its existing compose + Corefile + zone file.
2. Run each on `dns-net` with its static IP.
3. Root zone (Phase 1) delegates each TLD to its MagicDNS name (e.g. `.x → tld-x-01.ts.net`).
4. Each TLD container delegates SLD subdomains to Phase 4 SLD servers.

**Connections & Dependencies**
- Depends on: Phase 1 (root DNS delegation), Phase 2 (resolver forwarding).
- Consumed by: SLD servers (Phase 4), resolver (Phase 2) for TLD lookups.
- TLDs are independent of each other — .x does not depend on .web.

**Sleep Countermeasure Notes**
- All TLD containers on Oracle Cloud Always Free VM — no sleep.
- TLDs are always-critical for DNS resolution; do not place on sleeping free tiers.

**Free Tier Hosting Recommendation**
- **Oracle Cloud Always Free VM** — run all 6 TLD containers on the same VM as root DNS.

---
