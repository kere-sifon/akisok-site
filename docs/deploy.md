# Deploying akisok-site

Next.js standalone app on homelab-k8s. Photos resolve from Cloudinary at **build** time.
Argo CD deploys it from **homelab-gitops** `apps/akisok` (namespace `akisok`, shared with
akisok-agent's admin UI and pipeline). This repo builds the image and commits its tag there.
It has no cluster credentials.

```
push to main ──► censcan (source scans)
                   └─ homelab-k8s runner (LAN)
                        ├─ docker buildx --pull --platform linux/amd64 --push  (tag = github.sha,
                        │    Cloudinary build args from repo secrets)
                        ├─ censcan container scan of that tag
                        └─ promote (GitHub-hosted): commit the akisok-site newTag to apps/akisok
                             └─ Argo CD rolls out the Deployment
```

The akisok-agent admin UI pushes approved MDX to `main` here, so each approval runs this pipeline.

This repo is **public**, so it cannot call homelab-gitops's private `bump-image.yml`. The promote
job inlines the same steps; keep them in step with that file. A manual run with a `tag` input
promotes an existing image without rebuilding.

| Thing | Value |
| --- | --- |
| Image | `nexus-lan.keresifon.com/docker-hosted/akisok-site:<commit sha>` |
| Manifests | homelab-gitops `apps/akisok` (`site*.yaml`) |
| LAN URL | `https://akisok.k8s.keresifon.com` (shared Gateway `lab`) |
| Public URL | `https://akisok.keresifon.com` (Cloudflare Tunnel) |
| Secrets (not in git) | `akisok-site-env`, `nexus-pull` (shared with akisok-agent) |

## GitHub secrets

| Secret | What it is |
| --- | --- |
| `NEXUS_PUSH_USER` / `NEXUS_PUSH_PASSWORD` | Nexus user with push (and pull) on `docker-hosted`; also used by the image scan |
| `CLOUDINARY_CLOUD_NAME` / `CLOUDINARY_API_KEY` / `CLOUDINARY_API_SECRET` | Build args; without them posts fall back to placeholder images |
| `GITOPS_APP_CLIENT_ID` / `GITOPS_APP_PRIVATE_KEY` | homelab-gitops-bump app. **Org** secrets; this repo must be in their selected repositories |

## Cluster secrets (from the Mac)

Argo does not manage these, and `prune` is off, so they are never deleted by a sync.

```bash
make secrets       # .env.local -> akisok-site-env, then restart the site
make pull-secret   # nexus-pull (k8s-pull password from the nexus-k8s-pull Keychain item)
```

## Changing manifests, rollback

Edit `apps/akisok` in homelab-gitops. `kubectl edit` is undone by Argo. To roll back a release,
revert the `akisok: akisok-site <sha>` commit in homelab-gitops.

## Building locally

The cluster is x86_64 and the Mac is arm64. Without the Cloudinary build args, posts use
placeholders.

```bash
docker buildx build --platform linux/amd64 \
  --build-arg CLOUDINARY_CLOUD_NAME --build-arg CLOUDINARY_API_KEY --build-arg CLOUDINARY_API_SECRET \
  -t akisok-site:local --load .
```

## Cloudflare Tunnel

The tunnel has connectors on the Mac mini and in the cluster, so the target must be the gateway
hostname, never `*.svc.cluster.local`. For `akisok.keresifon.com`:

| Setting | Value |
| --- | --- |
| Service URL | `https://akisok.k8s.keresifon.com` |
| HTTP Host Header | `akisok.k8s.keresifon.com` |
| TLS | defaults (real gateway cert; do not enable "No TLS Verify") |

## Troubleshooting

- **Build never starts**: no runner with the `homelab-k8s` label is online for this repo.
- **`client-id` input must be set** in `promote`: this repo is not in the selected repositories of the
  `GITOPS_APP_*` org secrets.
- **Tag committed but nothing changed**: check `akisok` in Argo (https://argocd.k8s.keresifon.com).
- **Posts show placeholder images**: the Cloudinary repo secrets are missing or wrong.
- **`ImagePullBackOff`**: `nexus-pull` is missing or wrong (`make pull-secret`).
