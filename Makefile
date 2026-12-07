# akisok-site on homelab-k8s. Argo CD deploys it from homelab-gitops apps/akisok;
# see docs/deploy.md. These targets only manage the Secrets that stay out of git, and look.
export KUBECONFIG ?= $(HOME)/homelab-k8s/kubeconfig
NS := akisok
REGISTRY := nexus-lan.keresifon.com
ENV_FILE ?= .env.local
KEYCHAIN_SERVICE ?= nexus-k8s-pull

.PHONY: secrets pull-secret status logs restart

secrets:  ## sync .env.local into akisok-site-env, then restart the site
	@kubectl -n $(NS) create secret generic akisok-site-env \
	  --from-env-file=$(ENV_FILE) --dry-run=client -o yaml | kubectl apply -f -
	@kubectl -n $(NS) rollout restart deploy/akisok-site
	@kubectl -n $(NS) rollout status deploy/akisok-site --timeout=5m

pull-secret:  ## recreate nexus-pull (only after the namespace was rebuilt; shared with akisok-agent)
	@kubectl -n $(NS) create secret docker-registry nexus-pull \
	  --docker-server=$(REGISTRY) --docker-username=k8s-pull \
	  --docker-password="$$(security find-generic-password -s $(KEYCHAIN_SERVICE) -w)" \
	  --dry-run=client -o yaml | kubectl apply -f -

status:
	@kubectl -n $(NS) get deploy,pods,svc,httproute -o wide

logs:
	@kubectl -n $(NS) logs -f deploy/akisok-site --all-containers --max-log-requests=4

restart:
	@kubectl -n $(NS) rollout restart deploy/akisok-site
