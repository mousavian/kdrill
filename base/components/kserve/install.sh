# KServe v0.21.0 (InferenceService, ServingRuntime, ClusterServingRuntime, ...): the CRDs, the controller and
# its webhooks, in Standard mode (RawDeployment: plain Deployments, Services and HPAs, no Knative, no Istio).
# Used by the kubeflow-kserve course. https://kserve.github.io/website/
#
# No cert-manager: install.sh makes a self-signed certificate, stores it in the Secret the controller mounts
# (kserve-webhook-server-cert) and writes it into the webhook configurations as caBundle. The stock
# ClusterServingRuntimes (sklearn, huggingface, ...) are NOT installed: they point at multi-gigabyte images;
# the lessons write their own runtimes around a tiny model server.
KSERVE_VERSION="${KSERVE_VERSION:-v0.21.0}"
here="$KDRILL_HOME/base/components/kserve"
cache="${KDRILL_STATE_DIR:-$HOME/.kdrill}/cache/kserve-$KSERVE_VERSION"

# --- CRDs: the six serving.kserve.io CRDs (2.3 MB, the InferenceService one is 2 MB), downloaded once from the
# release and checked against crds.sha256. Too large for client-side apply's last-applied annotation.
mkdir -p "$cache"
sha_of() { shasum -a 256 "$1" 2>/dev/null | awk '{print $1}' || true; }
read -r sum file < "$here/crds.sha256"
if [[ "$(sha_of "$cache/$file")" != "$sum" ]]; then
  info "downloading $file ($KSERVE_VERSION, 2.3 MB)"
  curl -fsSL --retry 3 -o "$cache/$file.part" \
    "https://github.com/kserve/kserve/releases/download/$KSERVE_VERSION/$file" || die "could not download $file"
  [[ "$(sha_of "$cache/$file.part")" == "$sum" ]] || { rm -f "$cache/$file.part"; die "checksum mismatch for $file"; }
  mv "$cache/$file.part" "$cache/$file"
fi
kubectl apply --server-side --force-conflicts -f "$cache/$file" >/dev/null
crd_established() {
  local c
  for c in inferenceservices servingruntimes clusterservingruntimes clusterstoragecontainers trainedmodels inferencegraphs; do
    [[ "$(kubectl get crd "$c.serving.kserve.io" -o jsonpath='{.status.conditions[?(@.type=="Established")].status}' 2>/dev/null)" == True ]] || return 1
  done
}
wait_until 90 crd_established || die "the KServe CRDs were not established in time"

# --- self-signed webhook certificate (10 years), kept in the Secret so a reinstall reuses it
kubectl get ns kserve >/dev/null 2>&1 || kubectl create ns kserve >/dev/null
if ! kubectl -n kserve get secret kserve-webhook-server-cert >/dev/null 2>&1; then
  tmp="$(mktemp -d)"
  cat > "$tmp/openssl.cnf" <<'CNF'
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = kserve-webhook-server-service.kserve.svc
[ext]
basicConstraints = critical,CA:TRUE
keyUsage = critical,digitalSignature,keyEncipherment,keyCertSign
extendedKeyUsage = serverAuth
subjectAltName = DNS:kserve-webhook-server-service.kserve.svc,DNS:kserve-webhook-server-service.kserve.svc.cluster.local
CNF
  openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -config "$tmp/openssl.cnf" \
    -keyout "$tmp/tls.key" -out "$tmp/tls.crt" >/dev/null 2>&1 || { rm -rf "$tmp"; die "openssl could not create the webhook certificate"; }
  kubectl -n kserve create secret tls kserve-webhook-server-cert --cert="$tmp/tls.crt" --key="$tmp/tls.key" >/dev/null
  rm -rf "$tmp"
fi
ca="$(kubectl -n kserve get secret kserve-webhook-server-cert -o jsonpath='{.data.tls\.crt}')"
[[ -n "$ca" ]] || die "the webhook certificate Secret is empty"

# --- controller, RBAC, configuration, webhook configurations (CA bundle substituted)
sed "s|KDRILL_CA_BUNDLE|$ca|" "$here/controller.yaml" | kubectl apply --server-side --force-conflicts -f - >/dev/null
kubectl -n kserve rollout status deploy/kserve-controller-manager --timeout=300s >/dev/null

# The webhook must answer before the component counts as installed. The probe is an empty ServingRuntime: the
# validating webhook is reached and rejects it (no containers), a connection or certificate error is a failure.
probe_up() {
  local out
  out="$(kubectl create --dry-run=server -f - 2>&1 <<'YAML'
apiVersion: serving.kserve.io/v1alpha1
kind: ServingRuntime
metadata:
  name: kdrill-webhook-probe
  namespace: default
spec:
  supportedModelFormats: [{name: probe}]
YAML
)"
  [[ "$out" != *"failed calling webhook"* && "$out" != *"no endpoints"* && "$out" != *"connection refused"* && "$out" != *"x509"* && "$out" != *"i/o timeout"* && "$out" != *"context deadline"* && "$out" != *"Internal error"* ]]
}
wait_until 180 probe_up || die "the KServe webhook did not become ready"
info "kserve ${KSERVE_VERSION} ready (Standard mode)"
