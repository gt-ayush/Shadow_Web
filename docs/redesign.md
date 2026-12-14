# Shadow_Web — Architecture Redesign (Container Images + Tailscale Mesh)

**Status:** Design proposal  
**Constraint:** Zero code changes — this is an architecture reimagining only.  
**Goal:** Every DNS tier and service becomes an independent, versioned container image that can be added, removed, or scaled at its own level without touching any other container's code.

---

## 1. Objective

Rebuild the private Internet architecture (root DNS, recursive resolvers, TLD servers, SLD servers, registry, registrar, certificate authority, web/mail hosting, monitoring, logging, security) as a set of **independent container images** connected through a **Tailscale mesh network**. Each container advertises itself by a stable MagicDNS name (`name.ts.net`), so components discover each other by name — not by hard-coded IP or Compose service names.

Adding a new container at any level = build one new image, join the Tailnet, advertise a MagicDNS name. No other container's code changes.

---

## 2. Design Principles

| Principle | Meaning |
|-----------|---------|
| **VPS = Infrastructure only** | A VPS provides CPU/RAM/storage/networking. It does not define the architecture. It is merely the machine where workloads run. |
| **Pod = Logical server** | Each Pod is one independent Internet server (IP, ports, configuration, storage, service identity). |
| **Container = Individual service** | Each container performs exactly one task. Containers stay small and focused. |
| **Independent images** | Every tier ships its own image(s). One tier can be rebuilt or replaced without redeploying any other tier. |
| **Name-based discovery** | Services find each other via Tailscale MagicDNS (`name.ts.net`), never via static IPs. |
| **Plug-in by default** | Adding a new container at any level requires zero changes to existing containers. |

---

## 3. Architecture Diagram

```mermaid
flowchart TD
    %% === TAILSCALE MESH OVERLAY ===
    subgraph Tailnet["Tailscale Mesh VPN (tailnet.ts.net)"]
        TS[("Tailscale Control Plane")]
        TS1["MagicDNS + ACLs"]
        TS2["Free: up to 100 devices"]

        subgraph Funnel["Public Edge (Tailscale Funnel - free)"]
            FE[("Funnel")]
            FE1["443 / 8443 / 10000"]
            FE2["exposes services publicly"]
            FE3["name.tailnet.ts.net"]
        end
    end

    %% === LEVEL 0: DNS ROOT ===
    subgraph L0["Level 0 - Root DNS (independent images)"]
        RA[("root-a")]
        RA1["coredns:latest"]
        RA2["root-a.ts.net"]
        RB[("root-b")]
        RB1["coredns:latest"]
        RB2["root-b.ts.net"]
        RC[("root-c")]
        RC1["coredns:latest"]
        RC2["root-c.ts.net"]
        RD[("root-d")]
        RD1["coredns:latest"]
        RD2["root-d.ts.net"]
        RA --- RB --- RC --- RD
    end

    %% === LEVEL 1: RECURSIVE RESOLVER ===
    subgraph L1["Level 1 - Recursive Resolver"]
        RES1[("resolver-01")]
        RES1a["unbound + coreDNS forwarder"]
        RES1b["resolver-01.ts.net"]
        RES2[("resolver-02")]
        RES2a["unbound + coreDNS forwarder"]
        RES2b["resolver-02.ts.net"]
    end

    %% === LEVEL 2: TLD SERVERS ===
    subgraph L2["Level 2 - TLD Authoritative (6 independent images)"]
        TX[("tld-x-01")]
        TX1[".x zone"]
        TX2["tld-x-01.ts.net"]
        TW[("tld-web-01")]
        TW1[".web zone"]
        TW2["tld-web-01.ts.net"]
        TSHOP[("tld-shop-01")]
        TSHOP1[".shop zone"]
        TSHOP2["tld-shop-01.ts.net"]
        TC[("tld-cloud-01")]
        TC1[".cloud zone"]
        TC2["tld-cloud-01.ts.net"]
        TM[("tld-mail-01")]
        TM1[".mail zone"]
        TM2["tld-mail-01.ts.net"]
        TD[("tld-dev-01")]
        TD1[".dev zone"]
        TD2["tld-dev-01.ts.net"]
    end

    %% === LEVEL 3: SLD SERVERS ===
    subgraph L3["Level 3 - SLD Authoritative (6 independent images)"]
        EX[("ns-example-x")]
        EX1["example.x"]
        EX2["10.89.20.10"]
        SW[("ns-shop-web")]
        SW1["shop.web"]
        SW2["10.89.30.10"]
        SS[("ns-store-shop")]
        SS1["store.shop"]
        SS2["10.89.40.10"]
        CC[("ns-cluster-cloud")]
        CC1["cluster.cloud"]
        CC2["10.89.50.10"]
        SM[("ns-secure-mail")]
        SM1["secure.mail"]
        SM2["10.89.60.10"]
        LD[("ns-lab-dev")]
        LD1["lab.dev"]
        LD2["10.89.70.10"]
    end

    %% === LEVEL 4: REGISTRY ===
    subgraph L4["Level 4 - Registry Pod (independent images)"]
        RAPI[("registry-api")]
        RAPI1["Go binary"]
        RAPI2["registry-api.ts.net"]
        RDB[("postgresql")]
        RDB1["registry DB"]
        RED[("redis")]
        RED1["cache"]
        RW[("worker")]
        RW1["background jobs"]
        RM[("metrics exporter")]
    end

    %% === LEVEL 5: REGISTRAR ===
    subgraph L5["Level 5 - Registrar Pod"]
        RUI[("registrar web UI")]
        RUI1["registrar-ui.ts.net"]
        REGRAPI[("registrar REST API")]
        RAPI2B["registrar-api.ts.net"]
        RWRK[("registrar worker")]
    end

    %% === LEVEL 6: CERTIFICATE AUTHORITY ===
    subgraph L6["Level 6 - Private CA"]
        RCA[("offline root CA")]
        RCA1["air-gapped"]
        ICA[("intermediate CA")]
        CI[("certificate issuer")]
        ACME[("ACME server")]
        ACME1["future"]
    end

    %% === LEVEL 7: HOSTING ===
    subgraph L7["Level 7 - Web Hosting"]
        RP[("reverse proxy")]
        RP1["nginx"]
        AR[("app runtime")]
        SH[("static hosting")]
        HM[("metrics")]
    end

    %% === LEVEL 8: MAIL ===
    subgraph L8["Level 8 - Mail Infrastructure"]
        SMTP[("smtp")]
        IMAP[("imap")]
        SPAM[("spam filter")]
        MM[("metrics")]
    end

    %% === LEVEL 9: MONITORING ===
    subgraph L9["Level 9 - Monitoring Stack"]
        PR[("prometheus")]
        GR[("grafana")]
        LK[("loki")]
        AM[("alertmanager")]
    end

    %% === KEEP-ALIVE / HEARTBEAT ===
    subgraph KA["Sleep Countermeasure (free-tier safe)"]
        CRON[("keep-alive cron")]
        CRON1["cron-job.org / GitHub Actions"]
        CRON2["GET /health every 10-14 min"]
        CRON3["only where platform sleeps"]
        HB[("heartbeat sidecar")]
        HB1["per container"]
        HB2["reports to monitoring"]
    end

    %% === CONNECTIONS TO TAILSCALE ===
    RA -.-> TS
    RB -.-> TS
    RC -.-> TS
    RD -.-> TS

    RES1 -.-> TS
    RES2 -.-> TS

    TX -.-> TS
    TW -.-> TS
    TSHOP -.-> TS
    TC -.-> TS
    TM -.-> TS
    TD -.-> TS

    EX -.-> TS
    SW -.-> TS
    SS -.-> TS
    CC -.-> TS
    SM -.-> TS
    LD -.-> TS

    RAPI -.-> TS
    RDB -.-> TS
    RED -.-> TS
    RW -.-> TS
    RM -.-> TS

    RUI -.-> TS
    REGRAPI -.-> TS
    RWRK -.-> TS

    RCA -.-> TS
    ICA -.-> TS
    CI -.-> TS
    ACME -.-> TS

    RP -.-> TS
    AR -.-> TS
    SH -.-> TS
    HM -.-> TS

    SMTP -.-> TS
    IMAP -.-> TS
    SPAM -.-> TS
    MM -.-> TS

    PR -.-> TS
    GR -.-> TS
    LK -.-> TS
    AM -.-> TS

    TS -.-> FE

    %% DNS resolution flow (logical, not code)
    RES1 -.->|forwards to| RA
    RES1 -.->|forwards to| TX
    TX -.->|delegates to| EX
    TW -.->|delegates to| SW

    CRON -.->|pings| RES1
    CRON -.->|pings| RAPI
    CRON -.->|pings| RP
    HB -.->|reports to| PR
```

**Key property:** Adding a new container at any level = build one new image, join the Tailnet, advertise a MagicDNS name. No other container's code changes. No central orchestrator required.

---

## 4. Container Images Per Component

Each existing component becomes its own image. You reuse your current Dockerfiles / compose files as-is, just split them:

| Level | Component | Independent Image | MagicDNS Name |
|-------|-----------|-------------------|---------------|
| Root DNS | Root-A … Root-D | `shadowweb/coredns-root:latest` | `root-a.ts.net` … `root-d.ts.net` |
| Resolver | resolver-01/02 | `shadowweb/unbound-resolver:latest` | `resolver-01.ts.net`, `resolver-02.ts.net` |
| TLD | .x, .web, .shop, .cloud, .mail, .dev | `shadowweb/coredns-tld:latest` | `tld-x-01.ts.net` … |
| SLD | example.x, shop.web, store.shop, cluster.cloud, secure.mail, lab.dev | `shadowweb/coredns-sld:latest` | `ns-example-x.ts.net` … |
| Registry | API, PostgreSQL, Redis, Worker, Metrics | 5 separate images | `registry-api.ts.net` |
| Registrar | Web UI, REST API, Worker | 3 separate images | `registrar-ui.ts.net` |
| CA | Root CA, Intermediate CA, Issuer, ACME | 4 images | `ca-issuer.ts.net` |
| Hosting | Reverse Proxy, App Runtime, Static, Metrics | 4 images | `proxy.ts.net` |
| Mail | SMTP, IMAP, Spam Filter, Metrics | 4 images | `smtp.ts.net` |
| Monitoring | Prometheus, Grafana, Loki, Alertmanager | 4 images | `prometheus.ts.net` |

**Plug-in rule:** To add a new container at any level, build its image, run it with the Tailscale sidecar (or host-mode Tailscale on the VM), and it advertises itself via MagicDNS. Other levels discover it by name. Zero changes to existing containers.

---

## 5. Tailscale Integration — Yes, Use It

Tailscale is ideal because your components live on different free-tier hosts (some may sleep, some may be behind NAT/firewalls).

| Feature | How you use it | Cost |
|---------|----------------|------|
| **Mesh VPN** | Every container/VM gets a stable `100.x.y.z` Tailscale IP + `name.ts.net` MagicDNS | Free (personal, up to 100 devices) |
| **Tailscale Serve** | Expose a port (DNS 53, HTTP 80) privately inside the tailnet — no public internet exposure | Free |
| **Tailscale Funnel** | Expose one service publicly via `https://name.tailnet.ts.net` (ports 443/8443/10000) — for registrar UI or public API | Free (beta, bandwidth-limited) |
| **Subnet Router** | One Tailscale node advertises the whole VM subnet so other tailnet members reach all containers on it | Free |
| **ACLs** | Restrict which containers can talk to which (e.g. resolver can query root, but public can't query internal root directly) | Free |

**Deployment:** Install Tailscale on each VM/host (`curl -fsSL https://tailscale.com/install.sh \| sh`, then `tailscale up`). Containers on that host use host networking or a Tailscale sidecar container. No port forwarding, no public IPs, no firewall holes for inter-container traffic.

---

## 6. Free Container Hosting Comparison (2026)

Research summary of genuinely-free Docker/container tiers:

| Platform | Free RAM / CPU | Always-on? | Sleep behavior | Credit card? | Best for Shadow_Web |
|----------|---------------|------------|----------------|--------------|---------------------|
| **Oracle Cloud Always Free** | 4 OCPUs ARM + 24 GB RAM | Yes (VM you manage) | No — you run Docker yourself | Required | **Best fit** — run all containers on free VMs with Tailscale |
| **Koyeb** | 1 service, 512 MB, 0.1 vCPU | Scales to zero | Sleeps after 1 hr idle, wakes in 1–5 s | Sometimes | Resolver or API (tolerates cold start) |
| **Render** | 512 MB shared | Scales to zero | Sleeps after 15 min idle, 30–60 s wake | Required | Non-critical web UI |
| **Google Cloud Run** | 2M requests/month | Scales to zero | Scales to 0 when idle | Required | Event-driven pieces |
| **Railway** | $5 one-time credit, then ~$1/mo | Usage-based | Can sleep depending on plan | Required | Short-term demo |
| **Fly.io** | Trial only (no permanent free) | Trial | — | Required | Not recommended long-term |
| **Northflank** | Sandbox credits | While credit lasts | — | No | Short-term |
| **GitHub Codespaces / Actions** | Limited compute minutes | No | Ephemeral | No | CI only, not hosting |

### How many containers combined?

If you combine multiple free tiers, a realistic mix for Shadow_Web:

| Host | Containers | Role |
|------|-----------|------|
| Oracle Cloud VM 1 (Always Free) | ~20–30 | Root DNS ×4, Resolver ×2, TLD ×6, SLD ×6, Registry pod, Monitoring |
| Oracle Cloud VM 2 (Always Free, 2nd region) | ~10–15 | Registrar pod, CA, Hosting, Mail, Backup |
| Koyeb free | 1–2 | Resolver-02 backup or public API (tolerates sleep) |
| Render free | 1 | Registrar web UI (public-facing, tolerates cold start) |

**Combined: ~40–50 independent containers across 4 free-tier hosts** — covers the full DNS hierarchy + registry + registrar + CA + hosting + mail + monitoring. This matches the resource philosophy: **5–10 VPS → 50–100 pods → 200+ containers**, but at $0 using free tiers instead of paid VPSs.

---

## 7. The Sleep Problem — How to Tackle It

Free tier platforms (Render, Koyeb, Cloud Run, Railway) put idle containers to **sleep** (scale to zero) after 15–60 minutes of no traffic. The next request pays a **cold start** (30–90 seconds). This breaks DNS resolution and internal service calls.

### ❌ What NOT to do: keep-alive pings
A cron job hitting `/health` every 10 minutes keeps the container awake, but:
- Burns your free monthly hours fast (e.g. 750 hours ÷ 24/7 ≈ 10 days, then the platform suspends **all** your free services until the month resets).
- Often violates Terms of Service; platforms detect and suspend accounts doing this.
- Still doesn't protect against scheduled platform restarts or ephemeral storage wipes.

### ✅ What to do instead

| Strategy | How it works | Best for |
|----------|--------------|----------|
| **Run your own VM (Oracle Cloud Always Free)** | Install Docker + Tailscale on a free ARM VM. Containers never sleep because you control the OS. 24 GB RAM, 4 OCPUs. | **Primary recommendation** — hosts the bulk of Shadow_Web |
| **Accept scale-to-zero** | Design so cold starts are acceptable (e.g. public registrar UI). Internal DNS should never be on a sleeping tier. | Public-facing non-critical services |
| **Hybrid placement** | Always-critical (root DNS, resolver, registry DB) on Oracle VM; sleep-tolerant (registrar UI, docs) on Render/Koyeb. | Cost + reliability balance |
| **Secondary region failover** | Run resolver-01 on Oracle VM 1, resolver-02 on Oracle VM 2 (different region). If one sleeps/fails, the other answers. | HA for DNS |

### Recommended sleep-proof layout

```
Oracle Cloud Always Free VM 1 (Frankfurt)  ──┐
                                             ├── Tailscale mesh ── All containers reachable 24/7
Oracle Cloud Always Free VM 2 (São Paulo)  ──┘
                                             ├── Render free ── registrar UI (sleeps, OK)
                                             └── Koyeb free ── resolver-02 backup (sleeps, OK)
```

Root DNS, resolver, registry, and monitoring live on the Oracle VMs (no sleep). Only the public-facing web UI goes on a sleeping free tier.

---

## 8. Migration Path (zero code changes)

1. **Install Tailscale** on your existing VMs/hosts — no container code changes.
2. **Split compose files** into per-component images (reuse your existing Dockerfiles).
3. **Assign MagicDNS names** (`root-a.ts.net`, `registry-api.ts.net`, etc.).
4. **Update compose `networks`** to use Tailscale host network or sidecar — containers now address each other by `.ts.net` name instead of Compose service names or IPs.
5. **Deploy critical tiers** (root DNS, resolver, registry DB) to Oracle Cloud Always Free VMs; deploy sleep-tolerant tiers to Render/Koyeb free.
6. **Add monitoring** (Prometheus + Grafana) as its own container on the mesh to watch sleep/cold-start events.

---

## 9. What Stays the Same

- Your existing DNS zone files, Corefiles, and Ansible playbooks remain valid — they just get packaged into per-tier images.
- The directory structure (`dns/`, `playbooks/`, `registrar/`, `registry/`, `scripts/`, `docs/`) is unchanged.
- The resource philosophy is unchanged: **VPS = infrastructure, Pod = logical server, Container = individual service.**

---

## 10. What Changes

| Before | After |
|--------|-------|
| Phases documented in Markdown (`docs/phase-00..05.md`) | Independent container images per tier |
| Services addressed by Compose names / static IPs | Services addressed by MagicDNS (`name.ts.net`) |
| Single VM or ad-hoc placement | Tailscale mesh across free-tier hosts |
| Risk of sleep/cold-start on internal DNS | Critical tiers on self-managed Oracle VMs (never sleep) |
| Central orchestration assumed | Plug-in by default — add/remove containers at any level |
