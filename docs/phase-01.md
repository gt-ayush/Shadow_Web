# Phase 1 – Level 0: DNS Root Tier

**Objective**  
Deploy 4 independent CoreDNS container images (root-a, root-b, root-c, root-d) as the private root zone layer. Each is a standalone image; adding a 5th root server requires only building one new image and joining the Tailnet — zero changes to root-a through root-d.

**Required Documents / Artifacts**
- `dns/root/root-a/compose.yaml`, `dns/root/root-b/compose.yaml`, etc. — existing compose files (reused as-is)
- `dns/root/root-a/Corefile`, `dns/root/root-b/Corefile` — CoreDNS config (reused as-is)
- `dns/root/root-a/zone/db.root`, `dns/root/root-b/zone/db.root` — root zone files (reused as-is)
- `docs/Naming-Convention-Policy.md` — naming for root instances and MagicDNS names

**Independent Container Images**
| Image | Purpose | MagicDNS Name |
|-------|---------|---------------|
| `shadowweb/coredns-root-a:latest` | Root-A nameserver | `root-a.ts.net` |
| `shadowweb/coredns-root-b:latest` | Root-B nameserver | `root-b.ts.net` |
| `shadowweb/coredns-root-c:latest` | Root-C nameserver | `root-c.ts.net` |
| `shadowweb/coredns-root-d:latest` | Root-D nameserver | `root-d.ts.net` |

**Deployment Steps (no code changes)**
1. Build each image from its existing `compose.yaml` + `Corefile` + `zone/db.root`.
2. Run each container on `dns-net` with its static IP (e.g. root-a at 10.89.10.2).
3. Each container advertises itself via Tailscale MagicDNS (`root-a.ts.net`, etc.).
4. Root zone delegates to custom TLDs (.x, .web, .shop, .cloud, .mail, .dev).

**Connections & Dependencies**
- Root servers peer with each other (root-a ↔ root-b ↔ root-c ↔ root-d) for zone synchronization.
- Consumed by: recursive resolver (Phase 2), TLD servers (Phase 3).
- No dependency on registry, registrar, or hosting tiers.

**Sleep Countermeasure Notes**
- Deploy on Oracle Cloud Always Free VM (Phase 0) — no sleep.
- If using a sleeping free tier, root DNS must never sleep; keep it on a self-managed VM.

**Free Tier Hosting Recommendation**
- **Oracle Cloud Always Free VM** — root DNS is always-critical; do not place on Render/Koyeb free tiers that scale to zero.

---
