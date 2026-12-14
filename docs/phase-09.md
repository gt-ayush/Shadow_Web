# Phase 9 – Sleep Countermeasure & Production HA

**Objective**  
Guarantee that always-critical containers (root DNS, resolver, registry DB, monitoring) never sleep, while sleep-tolerant containers (registrar UI, static hosting) can use free tiers that scale to zero. Also add multi-region failover for DNS.

**Required Documents / Artifacts**
- `cron-job.org` or **GitHub Actions** schedule — external keep-alive scheduler (only for sleeping tiers)
- `docs/redesign.md` — architecture reference (this design)
- Tailscale ACL policy file — restrict which containers can talk to which
- Oracle Cloud VM 2 (second region) — failover host

**Sleep Countermeasure Strategy (do NOT use keep-alive pings on critical services)**

| Service | Hosting | Sleep Risk | Countermeasure |
|---------|---------|------------|----------------|
| Root DNS (root-a…d) | Oracle Cloud VM | None | Self-managed VM, no sleep |
| Recursive Resolver | Oracle Cloud VM | None | Self-managed VM, no sleep |
| Registry API + PostgreSQL | Oracle Cloud VM | None | Self-managed VM, no sleep |
| Monitoring (Prometheus/Grafana) | Oracle Cloud VM | None | Self-managed VM, no sleep |
| Resolver-02 (backup) | Koyeb free | Scales to zero | Acceptable failover |
| Registrar web UI | Render free | Scales to zero | Acceptable cold start |
| Static hosting | Render/Vercel free | Scales to zero | Acceptable cold start |

**Why not keep-alive cron pings?**
- Burns free monthly hours fast (750 hours ≈ 10 days at 24/7).
- Platforms detect and suspend accounts doing this.
- Does not protect against scheduled restarts or ephemeral storage wipes.
- **Never ping root DNS, resolver, or registry DB to keep them awake — put them on Oracle Cloud VMs instead.**

**Multi-Region Failover**
1. Deploy resolver-01 on Oracle Cloud VM 1 (Frankfurt).
2. Deploy resolver-02 on Oracle Cloud VM 2 (São Paulo).
3. Both join the same Tailscale tailnet via MagicDNS.
4. Clients use `resolver-01.ts.net` primary, `resolver-02.ts.net` failover.
5. If VM 1 sleeps/fails, VM 2 still answers DNS queries.

**Deployment Steps (no code changes)**
1. Provision second Oracle Cloud Always Free VM in a different region.
2. Install Docker + Tailscale; join the same tailnet.
3. Deploy critical containers on VM 1; replicate resolver (and optionally registry) on VM 2.
4. Configure Tailscale ACLs to restrict inter-service traffic (least privilege).
5. Verify: `dig @resolver-01.ts.net example.x A` works; if VM 1 down, `dig @resolver-02.ts.net example.x A` works.

**Free Tier Hosting Recommendation**
- Critical (no sleep): **Oracle Cloud Always Free VMs** (2 regions).
- Sleep-tolerant (public UI): **Render free** or **Koyeb free**.

---
