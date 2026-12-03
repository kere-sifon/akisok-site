# Deploying akisok-site to homelab-k8s

Next.js standalone app from this repo. Photos resolve from Cloudinary at **build** time.
The `akisok-site` Service is ClusterIP. It is exposed on the LAN at
https://akisok.k8s.keresifon.com through the shared Gateway API gateway (`lab` in namespace
`gateway`, 192.168.2.239, wildcard `*.k8s.keresifon.com` cert) via the HTTPRoute in `route.yaml`.
Public at https://akisok.keresifon.com through the existing Cloudflare Tunnel.

All commands run from the repo root.

## 1. Build and push

```bash
docker login nexus-lan.keresifon.com
# Production images need Cloudinary at build time or posts fall back to placeholders.
export CLOUDINARY_CLOUD_NAME CLOUDINARY_API_KEY CLOUDINARY_API_SECRET
make build
```

The cluster is x86_64; the Mac is arm64, so `deploy/deploy.sh` always builds `linux/amd64`.

## 2. Secrets (never committed)

```bash
export KUBECONFIG="$HOME/homelab-k8s/kubeconfig"
make secrets
```

That creates the `akisok` namespace, `akisok-site-env` from `.env.local`, and `nexus-pull`
(password from the macOS Keychain item `nexus-k8s-pull`).

## 3. Deploy

```bash
make deploy    # build + push + apply
# or
make apply     # existing TAG
```

Health check: `curl -s -o /dev/null -w '%{http_code}\n' https://akisok.k8s.keresifon.com/`
(expect `200`).

## 4. Cloudflare Tunnel

The tunnel has connectors on both the Mac mini and in the cluster, so the target must be the
gateway hostname, never a `*.svc.cluster.local` address (the Mac connector can't resolve it).

Cloudflare dashboard > Zero Trust > Networks > Tunnels > Public hostnames, for
`akisok.keresifon.com`:

- **Service URL:** `https://akisok.k8s.keresifon.com`
- **Additional application settings > HTTP Settings > HTTP Host Header:** `akisok.k8s.keresifon.com`
- **TLS:** leave on defaults (the gateway serves a real Let's Encrypt cert; do not enable
  "No TLS Verify").

Then confirm https://akisok.keresifon.com loads.

## 5. Cutover from Vercel

1. LAN curl above returns 200.
2. Tunnel hostname configured as in section 4; public URL loads.
3. Pause or disconnect the Vercel project so Git pushes only rebuild the cluster image.

## CI

See [../ci/README.md](../ci/README.md). Push to `main` on `kere-sifon/akisok-site` runs on the **homelab-k8s** runner.
