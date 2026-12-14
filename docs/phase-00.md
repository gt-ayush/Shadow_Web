# Phase 0 – Foundation & Tailscale Mesh

**Objective**  
Provision the base infrastructure: Oracle Cloud Always Free VM(s) running Docker + Tailscale. Every subsequent phase deploys independent container images onto this mesh. No code changes to existing components — only packaging and placement.

**Required Documents / Artifacts**
- `inventory.ini` — Ansible inventory listing the Oracle VM host(s)
- `playbooks/networks.yml` — defines `dns-net`, `registry-net`, `hosting-net` bridge networks
- `docs/Naming-Convention-Policy.md` — naming standard for containers, pods, networks, volumes
- Tailscale account (free personal plan, up to 100 devices)

**Independent Container Images**
| Image | Purpose | MagicDNS Name |
|-------|---------|---------------|
| `shadowweb/tailscale-node:latest` | Sidecar or host-mode Tailscale on the VM | `vps-01.ts.net` |
| `shadowweb/dns-net:latest` | Bridge network definition (dns-net, 10.89.10.0/24) | n/a (network) |

**Deployment Steps (no code changes)**
1. Provision Oracle Cloud Always Free ARM VM (4 OCPUs, 24 GB RAM).
2. Install Docker and Tailscale on the VM: `curl -fsSL https://tailscale.com/install.sh \| sh` then `tailscale up`.
3. Run the Tailscale sidecar container (host mode) so all containers on the VM join the tailnet.
4. Create Docker bridge networks (`dns-net`, `registry-net`, `hosting-net`) per `playbooks/networks.yml`.
5. Verify MagicDNS resolution: `ping root-a.ts.net` from any container on the mesh.

**Connections & Dependencies**
- This phase is the prerequisite for all other phases. Every later container joins the same Tailnet.
- No inter-container dependencies yet — pure infrastructure.

**Sleep Countermeasure Notes**
- Oracle Cloud Always Free VMs do not sleep. Containers run 24/7 as long as the VM is up.
- This is the recommended home for always-critical services (root DNS, resolver, registry DB).

**Free Tier Hosting Recommendation**
- **Oracle Cloud Always Free** — one or two VMs in different regions. This is the only free tier that guarantees no sleep for long-running containers.

---
