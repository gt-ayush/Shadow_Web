# Phase 4 – Level 3: SLD Authoritative Tier

**Objective**  
Deploy 6 independent CoreDNS container images, one per second-level domain (example.x, shop.web, store.shop, cluster.cloud, secure.mail, lab.dev). Each SLD is its own image; adding a new domain requires only one new image.

**Required Documents / Artifacts**
- `dns/sld/*/compose.yaml` — existing compose files (reused)
- `dns/sld/*/Corefile`, `dns/sld/*/zone/db.*` — zone files (reused)
- `docs/Naming-Convention-Policy.md` — naming for SLD instances and records

**Independent Container Images**
| Image | SLD Domain | MagicDNS Name | Static IP |
|-------|------------|---------------|-----------|
| `shadowweb/coredns-sld-example-x:latest` | example.x | `ns-example-x.ts.net` | 10.89.20.10 |
| `shadowweb/coredns-sld-shop-web:latest` | shop.web | `ns-shop-web.ts.net` | 10.89.30.10 |
| `shadowweb/coredns-sld-store-shop:latest` | store.shop | `ns-store-shop.ts.net` | 10.89.40.10 |
| `shadowweb/coredns-sld-cluster-cloud:latest` | cluster.cloud | `ns-cluster-cloud.ts.net` | 10.89.50.10 |
| `shadowweb/coredns-sld-secure-mail:latest` | secure.mail | `ns-secure-mail.ts.net` | 10.89.60.10 |
| `shadowweb/coredns-sld-lab-dev:latest` | lab.dev | `ns-lab-dev.ts.net` | 10.89.70.10 |

**Deployment Steps (no code changes)**
1. Build each image from its existing compose + Corefile + zone file.
2. Run each on `dns-net` with its static IP.
3. Parent TLD (Phase 3) delegates each SLD to its MagicDNS name (e.g. `example.x → ns-example-x.ts.net`).
4. Each SLD container serves A, CNAME, MX, TXT records for its domain.

**Connections & Dependencies**
- Depends on: Phase 3 (TLD delegation), Phase 2 (resolver forwarding).
- SLDs are independent of each other — example.x does not depend on shop.web.
- No dependency on registry, registrar, CA, hosting, or mail.

**Sleep Countermeasure Notes**
- All SLD containers on Oracle Cloud Always Free VM — no sleep.
- SLDs are always-critical for their domains; do not place on sleeping free tiers.

**Free Tier Hosting Recommendation**
- **Oracle Cloud Always Free VM** — run all 6 SLD containers on the same VM as TLDs and root DNS.

---
