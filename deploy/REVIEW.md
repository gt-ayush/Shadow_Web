# Shadow_Web Deploy — Review Checklist

Use this document to review the deployment before marking it complete.

---

## 1. Design Principle

**One image per ROLE, not per instance.**

| Role | Dockerfile | Image | Runs as |
|------|-----------|-------|---------|
| Root DNS | `deploy/Dockerfile.root` | `shadowweb/root:latest` | root-a (main), root-b (secondary), ... |
| Recursive Resolver | `deploy/Dockerfile.resolver` | `shadowweb/resolver:latest` | resolver-01 (main), resolver-02 (secondary), ... |
| TLD DNS | `deploy/Dockerfile.tld` | `shadowweb/tld:latest` | tld-x-01, tld-web-01, ... |
| SLD DNS | `deploy/Dockerfile.sld` | `shadowweb/sld:latest` | ns-example-x, ns-shop-web, ... |
| Registry API | `deploy/Dockerfile.registry-api` | `shadowweb/registry-api:latest` | registry-api |
| Registrar API | `deploy/Dockerfile.registrar-api` | `shadowweb/registrar-api:latest` | registrar-api |
| PostgreSQL | `deploy/Dockerfile.postgres` | `shadowweb/postgres:latest` | registry-db |
| Redis | `deploy/Dockerfile.redis` | `shadowweb/redis:latest` | registry-redis |

Each image is generic. Instances differ only by mounted config volumes and static IP.

---

## 2. Prerequisites

- [ ] Podman installed and working (`podman --version`)
- [ ] Rootless Podman confirmed (`podman info --format '{{.Host.Security.Rootless}}'` → `true`)
- [ ] Tailscale installed and logged in (`tailscale status`)
- [ ] Existing source files unchanged (no edits to `dns/`, `registry/`, `registrar/`, `scripts/`, `playbooks/`)

---

## 3. Setup Script

- [ ] `deploy/setup.sh` exists and is executable (`chmod +x`)
- [ ] Supports `up`, `down`, `status`, `connect` subcommands
- [ ] Builds all 8 role images from their respective Dockerfiles
- [ ] Creates all 4 bridge networks with correct subnets
- [ ] **Interactive:** For each role, asks MAIN or SECONDARY
- [ ] MAIN = primary instance (root-a, resolver-01, etc.)
- [ ] SECONDARY = user-specified name and IP (root-b, resolver-02, etc.)
- [ ] Can run setup multiple times to add more secondaries
- [ ] Mounts existing config files as read-only volumes (no copies)
- [ ] Uses static IPs for every container
- [ ] Publishes non-DNS ports to host; keeps DNS (53) internal
- [ ] Prints connection info after `up`

---

## 4. Interactive Setup Flow

```
./deploy/setup.sh up

Role: Root DNS
  1) MAIN    - Primary instance (root-a)
  2) SECONDARY - Additional instance (custom name)
  3) SKIP    - Skip this role
Select [1/2/3]: 1
→ Deploys root-a @ 10.89.10.2

Role: Recursive Resolver
  1) MAIN    - Primary instance (resolver-01)
Select [1/2/3]: 1
→ Deploys resolver-01 @ 10.89.10.10

Role: TLD DNS
TLD options: x, web, shop, cloud, mail, dev
Enter TLD (e.g. x): x
→ Deploys tld-x-01 @ 10.89.10.20

... etc for SLD, PostgreSQL, Redis, Registry API, Registrar API
```

---

## 5. Networking

| Network | Subnet | Purpose |
|---------|--------|---------|
| `dns-net` | `10.89.10.0/24` | DNS tier (root, resolver, TLD, SLD) |
| `registry-net` | `10.89.20.0/24` | Registry tier (PostgreSQL, Redis, API) |
| `hosting-net` | `10.89.30.0/24` | Hosting tier (Registrar API) |
| `dns-net-legacy` | `10.89.0.0/24` | Registrar compatibility — runs `registry-proxy` at `10.89.0.12` |

---

## 6. Service Verification (after `setup.sh up`)

| Service | IP | Port | Expected Result |
|---------|-----|------|-----------------|
| root-a | 10.89.10.2 | 53 | `dig @10.89.10.2 a.root. A` → `10.89.10.2` |
| root-b | 10.89.10.3 | 53 | `dig @10.89.10.3 b.root. A` → `10.89.10.4` |
| resolver-01 | 10.89.10.10 | 53 | `dig @10.89.10.10 example.x. A` → `10.89.20.100` |
| tld-x-01 | 10.89.10.20 | 53 | `dig @10.89.10.20 x. NS` → delegation |
| ns-example-x | 10.89.10.80 | 53 | `dig @10.89.10.80 example.x. A` → `10.89.20.100` |
| registry-db | 10.89.20.10 | 5432 | `pg_isready -h 10.89.20.10` → accepting |
| registry-redis | 10.89.20.11 | 6379 | `redis-cli -h 10.89.20.11 ping` → `PONG` |
| registry-api | 10.89.20.12 | 8080 | `curl http://10.89.20.12:8080/` → "Registry API Operational" |
| registrar-api | 10.89.30.20 | 9090 | `curl http://10.89.30.20:9090/api/v1/register` → 405 (GET not allowed) |
| registry-proxy | 10.89.0.12 | 8080 | Forwards to `10.89.20.12:8080` (for registrar hardcoded IP) |

---

## 7. Tailscale

- [ ] Tailscale running on host (`tailscale status` shows device)
- [ ] MagicDNS enabled (`tailscale dns status` shows enabled)
- [ ] Subnet routes advertised (`10.89.10.0/24`, `10.89.20.0/24`, `10.89.30.0/24`)
- [ ] Subnet Router toggle enabled in Tailscale admin console for this host
- [ ] Remote device can ping `10.89.10.10` and query DNS

---

## 8. Zero-Code-Change Verification

- [ ] No file under `dns/`, `registry/`, `registrar/`, `scripts/`, `playbooks/` was modified
- [ ] All configs are mounted as volumes at runtime, not copied into images
- [ ] Existing compose files, Corefiles, zone files, Go source, SQL migrations unchanged

---

## 9. Teardown

- [ ] `./deploy/setup.sh down` stops all containers
- [ ] `./deploy/setup.sh down` removes all custom networks
- [ ] `podman ps -a` shows no Shadow_Web containers
- [ ] `podman network ls` shows only default `host` network

---

## 10. Sign-off

| Reviewer | Date | Status | Notes |
|----------|------|--------|-------|
| | | ☐ Pass ☐ Fail | |
| | | ☐ Pass ☐ Fail | |
