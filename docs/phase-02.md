# Phase 2 – Level 1: Recursive Resolver Tier

**Objective**  
Deploy independent recursive resolver containers (resolver-01, resolver-02) using Unbound + CoreDNS forwarder. Each resolver forwards unresolved queries to the private root servers (root-a … root-d) discovered via MagicDNS.

**Required Documents / Artifacts**
- `dns/resolver/resolver-01/compose.yaml`, `dns/resolver/resolver-02/compose.yaml` — existing compose files (reused)
- `dns/resolver/resolver-01/Corefile`, `dns/resolver/resolver-01/unbound.conf` — config (reused)
- `dns/resolver/issue.md` — troubleshooting ledger (reused for reference)
- `docs/Naming-Convention-Policy.md` — naming for resolver instances

**Independent Container Images**
| Image | Purpose | MagicDNS Name |
|-------|---------|---------------|
| `shadowweb/unbound-resolver-01:latest` | Recursive resolver #1 | `resolver-01.ts.net` |
| `shadowweb/unbound-resolver-02:latest` | Recursive resolver #2 (failover) | `resolver-02.ts.net` |

**Deployment Steps (no code changes)**
1. Build each image from its existing compose + Corefile + unbound.conf.
2. Run each on `dns-net` with static IP (resolver-01 at 10.89.10.10).
3. Configure Unbound to forward to `root-a.ts.net` and `root-b.ts.net` (MagicDNS names, not IPs).
4. resolver-02 is a standby failover; clients can use either resolver.

**Connections & Dependencies**
- Depends on: Phase 1 (root DNS servers reachable via MagicDNS).
- Consumed by: TLD servers (Phase 3), SLD servers (Phase 4), all client DNS lookups.
- No dependency on registry, registrar, CA, hosting, or mail.

**Sleep Countermeasure Notes**
- resolver-01 on Oracle Cloud Always Free VM (no sleep).
- resolver-02 can be on a sleeping free tier (Koyeb/Render) as a backup — if it sleeps, resolver-01 still answers.

**Free Tier Hosting Recommendation**
- Primary: **Oracle Cloud Always Free VM**. Backup: **Koyeb free** (tolerates cold start).

---
