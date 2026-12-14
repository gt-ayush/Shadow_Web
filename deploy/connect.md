# Shadow_Web — Connection Guide (Post-Setup)

This document tells you **how to connect** to every service after running `./deploy/setup.sh up`.

---

## 1. Quick Start

```bash
# 1. Build and deploy everything
./deploy/setup.sh up

# 2. Check status
./deploy/setup.sh status

# 3. See connection details
./deploy/setup.sh connect

# 4. Tear down when done
./deploy/setup.sh down
```

---

## 2. Network Layout

| Network | Subnet | Purpose |
|---------|--------|---------|
| `dns-net` | `10.89.10.0/24` | DNS tier (root, resolver, TLD, SLD) |
| `registry-net` | `10.89.20.0/24` | Registry tier (PostgreSQL, Redis, API) |
| `hosting-net` | `10.89.30.0/24` | Hosting tier (Registrar API) |
| `dns-net-legacy` | `10.89.0.0/24` | Registrar compatibility — runs `registry-proxy` at `10.89.0.12` |

---

## 3. Registry Proxy (Important)

The registrar source code has a **hardcoded registry URL** (`10.89.0.12:8080`). Since we can't modify code, a **socat proxy** container runs on `dns-net-legacy` at `10.89.0.12:8080` and forwards to the real Registry API at `10.89.20.12:8080` (on `registry-net`).

The proxy container is connected to **both** networks so it can forward traffic.

---

## 4. DNS Tier — How to Query

The recursive resolver is the single entry point for all DNS lookups:

```bash
# From inside the dns-net network:
podman run --rm --network dns-net alpine \
  sh -c "apk add -q bind-tools >/dev/null 2>&1 && \
  dig @10.89.10.10 example.x. A +short"
```

### DNS Addresses

| Service | IP | Port | Protocol |
|---------|-----|------|----------|
| Recursive Resolver (resolver-01) | `10.89.10.10` | 53 | tcp/udp |
| Root-A | `10.89.10.2` | 53 | tcp/udp |
| Root-B | `10.89.10.3` | 53 | tcp/udp |
| TLD .x | `10.89.10.20` | 53 | tcp/udp |
| TLD .web | `10.89.10.30` | 53 | tcp/udp |
| TLD .shop | `10.89.10.40` | 53 | tcp/udp |
| TLD .cloud | `10.89.10.50` | 53 | tcp/udp |
| TLD .mail | `10.89.10.60` | 53 | tcp/udp |
| TLD .dev | `10.89.10.70` | 53 | tcp/udp |
| SLD example.x | `10.89.10.80` | 53 | tcp/udp |
| SLD shop.web | `10.89.10.81` | 53 | tcp/udp |
| SLD store.shop | `10.89.10.82` | 53 | tcp/udp |
| SLD cluster.cloud | `10.89.10.83` | 53 | tcp/udp |
| SLD secure.mail | `10.89.10.84` | 53 | tcp/udp |
| SLD lab.dev | `10.89.10.85` | 53 | tcp/udp |

### What resolves through the resolver (10.89.10.10)

```
a.root.          → 10.89.10.2
b.root.          → 10.89.10.4
x.               → ns1.nic.x. (10.89.10.20)
web.             → ns1.nic.web. (10.89.10.30)
shop.            → ns1.nic.shop. (10.89.10.40)
cloud.           → ns1.nic.cloud. (10.89.10.50)
mail.            → ns1.nic.mail. (10.89.10.60)
dev.             → ns1.nic.dev. (10.89.10.70)
example.x        → 10.89.20.100
blog.example.x   → 10.89.20.100
api.example.x    → 10.89.20.101
shop.web         → 10.89.30.100
portal.shop.web  → 10.89.30.100
checkout.shop.web → 10.89.30.101
store.shop       → 10.89.40.100
api.store.shop   → 10.89.40.101
cluster.cloud    → 10.89.50.100
node1.cluster.cloud → 10.89.50.101
secure.mail      → 10.89.60.100
smtp.secure.mail → 10.89.60.101
lab.dev          → 10.89.70.100
git.lab.dev      → 10.89.70.101
```

---

## 5. Registry Tier — How to Connect

| Service | IP | Port | Protocol |
|---------|-----|------|----------|
| PostgreSQL | `10.89.20.10` | 5432 | tcp |
| Redis | `10.89.20.11` | 6379 | tcp |
| Registry API (Go) | `10.89.20.12` | 8080 | tcp |

### PostgreSQL

```bash
# From inside registry-net:
podman run --rm --network registry-net \
  -e PGPASSWORD=secure_registry_password \
  docker.io/library/postgres:16-alpine \
  psql -h 10.89.20.10 -U registry_admin -d tld_registry -c "\l"
```

### Registry API

```bash
# Health check (returns "Registry API Operational" + 404 on root):
curl http://10.89.20.12:8080/

# Register a domain:
curl -X POST http://10.89.20.12:8080/domains/register \
  -H 'Content-Type: application/json' \
  -d '{
    "domain": "myapp",
    "tld": "x",
    "owner_org": "MyOrg",
    "owner_email": "admin@myapp.x",
    "nameservers": [
      {"hostname": "ns1.myapp.x", "ipv4": "10.89.10.90"}
    ]
  }'
```

---

## 6. Registrar Tier — How to Connect

| Service | IP | Port | Protocol |
|---------|-----|------|----------|
| Registrar API (Go) | `10.89.30.20` | 9090 | tcp |

The registrar code has a **hardcoded registry URL** (`10.89.0.12:8080`). A socat proxy runs on `dns-net-legacy` at that address and forwards to the Registry API at `10.89.20.12:8080`.

```bash
# Register through the registrar (via proxy):
curl -X POST http://10.89.0.12:8080/domains/register \
  -H 'Content-Type: application/json' \
  -d '{
    "domain": "myapp",
    "tld": "x",
    "owner_org": "MyOrg",
    "owner_email": "admin@myapp.x",
    "nameservers": [
      {"hostname": "ns1.myapp.x", "ipv4": "10.89.10.90"}
    ]
  }'
```

> The registrar returns `401 Unauthorized Registrar or Invalid API Key` unless you use the API key `sec_key_alpha_99887766` (from `002_seed_data.sql`). That is an application-level check, not a network error.

---

## 7. Tailscale — Public / Remote Access

The host runs Tailscale with MagicDNS enabled.

| Item | Value |
|------|-------|
| Tailscale IP | `100.87.72.103` (check with `tailscale ip -4`) |
| MagicDNS name | `blackarch.ts.net` (check with `tailscale status --self`) |
| Advertised subnet routes | `10.89.10.0/24`, `10.89.20.0/24`, `10.89.30.0/24` |

### To access from another Tailscale device:

1. On this host, run:
   ```bash
   sudo tailscale up --advertise-routes=10.89.10.0/24,10.89.20.0/24,10.89.30.0/24 --accept-routes
   ```
2. In the Tailscale admin console (https://login.tailscale.com/admin/machines), enable **Subnet Router** for this machine (`blackarch`).
3. From any other device in your tailnet, you can now reach:
   - `dig @100.87.72.103 example.x. A` (DNS resolver)
   - `curl http://10.89.20.12:8080/` (Registry API)
   - `curl http://10.89.30.20:9090/` (Registrar API)

---

## 8. Universal Dockerfile

All service images are built from per-role Dockerfiles in `deploy/`:

| Role | Dockerfile | Image |
|------|-----------|-------|
| Root DNS | `deploy/Dockerfile.root` | `shadowweb/root:latest` |
| Recursive Resolver | `deploy/Dockerfile.resolver` | `shadowweb/resolver:latest` |
| TLD DNS | `deploy/Dockerfile.tld` | `shadowweb/tld:latest` |
| SLD DNS | `deploy/Dockerfile.sld` | `shadowweb/sld:latest` |
| Registry API | `deploy/Dockerfile.registry-api` | `shadowweb/registry-api:latest` |
| Registrar API | `deploy/Dockerfile.registrar-api` | `shadowweb/registrar-api:latest` |
| PostgreSQL | `deploy/Dockerfile.postgres` | `shadowweb/postgres:latest` |
| Redis | `deploy/Dockerfile.redis` | `shadowweb/redis:latest` |

Each image is generic — instances differ only by mounted config volumes and static IP.

---

## 9. Troubleshooting

| Problem | Fix |
|---------|-----|
| Container won't start | Check `podman logs <name>` |
| DNS resolution fails | Verify resolver-01 is running: `podman ps --filter name=resolver-01` |
| Subdomain query times out first time | Unbound caching — retry, it resolves on second attempt |
| Can't reach from host | Enable Tailscale Subnet Router in admin console |
| Registrar returns 401 | Use API key `sec_key_alpha_99887766` (app-level auth) |
| Proxy can't reach registry | Verify `registry-proxy` is connected to both `dns-net-legacy` and `registry-net` |
| Port already in use | Another container is using that IP/port; run `./deploy/setup.sh down` first |

---

## 10. File Layout

```
deploy/
├── Dockerfile.root             # CoreDNS image for root servers
├── Dockerfile.resolver         # Unbound image for resolvers
├── Dockerfile.tld              # CoreDNS image for TLD servers
├── Dockerfile.sld              # CoreDNS image for SLD servers
├── Dockerfile.registry-api     # Go image for registry API
├── Dockerfile.registrar-api    # Go image for registrar API
├── Dockerfile.postgres         # PostgreSQL image
├── Dockerfile.redis            # Redis image
├── setup.sh                    # Build + deploy + teardown script
├── connect.md                  # This file — how to connect after setup
└── REVIEW.md                   # Review checklist (see below)
```
