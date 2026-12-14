# agents.md — Guide for Other Agents Working on Shadow_Web

**Project:** Shadow_Web — a private, self-hosted Internet (root DNS, recursive resolvers, TLD/SLD servers, registry, registrar, CA, web/mail hosting, monitoring) running on Podman containers, deployed on Oracle Cloud Free Tier VMs, connected via Tailscale mesh.

**Constraint (non-negotiable):** Zero code changes to existing components. All work is architecture, packaging, and placement only.

---

## 1. What Shadow_Web Is

A private Internet replica where every Internet component is an **independent container image** (Pod = logical server, Container = individual service). Components find each other via **Tailscale MagicDNS** (`name.ts.net`), not by hard-coded IP or Compose service names. Adding a new container at any level = build one new image, join the Tailnet, advertise a MagicDNS name. No other container's code changes.

**Core tiers (levels):**
- Level 0: DNS Root (root-a…d, CoreDNS)
- Level 1: Recursive Resolver (resolver-01/02, Unbound + CoreDNS forwarder)
- Level 2: TLD Authoritative (6 TLDs: .x, .web, .shop, .cloud, .mail, .dev)
- Level 3: SLD Authoritative (6 SLDs: example.x, shop.web, etc.)
- Level 4: Registry (Go API, PostgreSQL, Redis, worker, metrics)
- Level 5: Registrar + Private CA (web UI, REST API, worker + root/intermediate CA, issuer, ACME)
- Level 7-8: Web Hosting & Mail (reverse proxy, app runtime, static, SMTP, IMAP, spam filter)
- Level 9: Monitoring (Prometheus, Grafana, Loki, Alertmanager)

---

## 2. What Has Been Done (Do Not Redo)

- **Graph build** (`/graphify .`): graphify-out/ contains `graph.json`, `graph.html`, `GRAPH_REPORT.md`, `manifest.json`, `cost.json`. 522 nodes, 521 edges, 55 communities. Do not re-run graphify unless asked — it costs tokens and time.
- **Architecture redesign** (`docs/redesign.md`): Mermaid flowchart of the full mesh with Tailscale overlay, Funnel public edge, keep-alive countermeasure.
- **Phase documents** (`docs/phase-00.md` … `docs/phase-09.md`): 10 phases covering foundation, DNS root, resolver, TLD, SLD, registry, registrar+CA, hosting+mail, monitoring, and sleep countermeasure/HA.
- **Free-tier research:** Oracle Cloud Always Free (4 OCPUs, 24 GB RAM ARM) is the only free tier that guarantees no sleep for long-running containers. Render/Koyeb/Cloud Run scale to zero after idle.

---

## 3. What to Do (Guidelines)

| Area | Do |
|------|----|
| **New components** | Create a new `docs/phase-XX.md` following the same template (Objective, Required Documents, Independent Container Images table, Deployment Steps, Connections & Dependencies, Sleep Countermeasure Notes, Free Tier Recommendation). |
| **Container images** | Name them `shadowweb/<component>:latest`. Assign a MagicDNS name (`<name>.ts.net`). Keep each image single-purpose. |
| **Networking** | Use Tailscale host mode or sidecar on each VM. Address services by `*.ts.net` MagicDNS. Use `dns-net`, `registry-net`, `hosting-net` bridge networks per `docs/Naming-Convention-Policy.md`. |
| **Discovery** | Services connect via MagicDNS names (e.g. `registry-api.ts.net`), never via static IPs or Compose service names. |
| **Sleep-critical services** | Root DNS, resolver, registry DB, Prometheus → Oracle Cloud Always Free VMs (no sleep). Never put these on Render/Koyeb free tiers. |
| **Sleep-tolerant services** | Public registrar UI, static hosting → Render/Koyeb free (acceptable cold start). |
| **Failover** | Deploy resolver-01 on Oracle VM region A, resolver-02 on Oracle VM region B. Both on same Tailscale tailnet. |
| **Updating phase docs** | Keep the template consistent across all `docs/phase-*.md`. |
| **Naming** | Follow `docs/Naming-Convention-Policy.md` for containers, pods, networks, volumes, MagicDNS names. |

---

## 4. What NOT to Do (Constraints)

| Area | Don't |
|------|-------|
| **Code** | Do not modify existing source code (`registrar/api/main.go`, `registry/api/main.go`, Corefiles, zone files, compose YAML, playbooks, Ansible, shell scripts). Zero code changes. |
| **Graph** | Do not re-run `/graphify .` unless explicitly asked — it has already been built and re-running costs tokens/time. |
| **Sleep** | Do not put root DNS, recursive resolver, registry PostgreSQL, or Prometheus on Render/Koyeb/Cloud Run free tiers that scale to zero. |
| **Keep-alive pings** | Do not set up cron jobs hitting `/health` to keep containers awake. It burns free hours (~10 days at 24/7 against a 750-hour month), may violate ToS, and doesn't protect against platform restarts. |
| **Hard-coded IPs** | Do not address services by static IP or Docker Compose service names in inter-container communication. Use MagicDNS (`*.ts.net`). |
| **Single points of failure** | Do not run the only copy of root DNS or resolver on a sleeping free tier. |
| **New phases without template** | Do not create phase docs that skip sections (Objective, Required Documents, Independent Container Images, Deployment Steps, Connections, Sleep Notes, Free Tier Rec). |
| **Public exposure without Funnel** | Do not open host firewall ports or configure port forwarding. Use Tailscale Funnel (`https://name.tailnet.ts.net`) for public exposure if needed. |

---

## 5. Key Files & Directories

```
Shadow_Web/
├── agents.md                  # this file — read first
├── README.md                  # project objectives & design philosophy
├── inventory.ini              # Ansible inventory (Oracle VM host)
├── playbooks/*.yml            # Ansible playbooks (deploy DNS root/resolver/SLD/TLD/registry, networks)
├── docs/
│   ├── Naming-Convention-Policy.md   # naming standard (follow it)
│   ├── redesign.md             # architecture diagram + Tailscale + sleep countermeasure
│   ├── phase-00.md ... phase-09.md   # per-phase deployment guides (template to follow)
│   └── ...                     # other existing docs
├── dns/
│   ├── root/root-a, root-b/    # CoreDNS root servers (compose, Corefile, zone files)
│   ├── resolver/resolver-01/   # recursive resolver
│   ├── tld/*/                  # 6 TLD servers (.x, .web, .shop, .cloud, .mail, .dev)
│   └── sld/*/                  # 6 SLD authoritative servers
├── registrar/api/              # Go registrar API (do not modify code)
├── registry/api/               # Go registry API (do not modify code)
├── registry/database/migrations/ # SQL schema + seed data (do not modify)
├── scripts/local_backup.sh     # pg_dumpall + systemd timer backup
└── graphify-out/               # graphify build output (gitignored, do not edit manually)
```

---

## 6. Common Operations

| Operation | Command / Notes |
|-----------|-----------------|
| Join Tailscale on a VM | `curl -fsSL https://tailscale.com/install.sh \| sh` then `tailscale up` |
| Verify MagicDNS | `ping <service>.ts.net` from any container on the mesh |
| Check graph output | `ls graphify-out/` — `graph.json`, `graph.html`, `GRAPH_REPORT.md` |
| Read graph report | `graphify-out/GRAPH_REPORT.md` (God Nodes, Surprising Connections, Suggested Questions) |
| Add a new phase | Copy `docs/phase-00.md` template, rename to `docs/phase-XX.md`, fill in sections |
| Build a container image | From existing Dockerfile/compose in the component dir; tag `shadowweb/<name>:latest` |
| Deploy on Oracle VM | Install Docker + Tailscale, run container on appropriate bridge network |

---

## 7. Template for New `docs/phase-XX.md`

Copy this structure exactly:

```markdown
# Phase XX – Level N: <Name>

**Objective**  
One sentence.

**Required Documents / Artifacts**  
- existing files reused (no code changes)

**Independent Container Images**  
\| Image \| Purpose \| MagicDNS Name \|

**Deployment Steps (no code changes)**  
1. ...

**Connections & Dependencies**  
- Depends on: ...
- Consumed by: ...

**Sleep Countermeasure Notes**  
- Oracle VM vs. sleeping tier, why

**Free Tier Hosting Recommendation**  
- Oracle Cloud Always Free / Render / Koyeb
```

---

## 8. Context for Other Agents

- You are working in `/home/ayush/Desktop/repo/Shadow_Web`.
- The repo is a git repo; `graphify-out/` is gitignored (`.gitignore` line 84).
- The graphify skill was used to build a knowledge graph of the codebase; outputs are in `graphify-out/`.
- The redesign targets free-tier hosting at $0 using Oracle Cloud Always Free VMs + Tailscale, with sleep-tolerant services on Render/Koyeb free.
- If asked about "the graph," refer to `graphify-out/GRAPH_REPORT.md` — do not rebuild unless requested.
- If asked about architecture, refer to `docs/redesign.md` and the phase docs.

---

## 9. Escalation / Questions

If an agent is unsure about:
- Whether a change counts as "code change" → ask; default to **no modification**.
- Which free tier to use for a new service → default to **Oracle Cloud Always Free** for critical, **Render/Koyeb** for sleep-tolerant public UIs.
- Whether to re-run graphify → **no**, unless explicitly requested.
