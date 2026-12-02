# Katib v0.19.0 (Experiment, Suggestion, Trial): CRDs, controller, DB manager, PostgreSQL and the
# webhook configurations. Used by the kubeflow-katib course. https://www.kubeflow.org/docs/components/katib/
#
# No UI, no cert-manager (the controller generates its own webhook certificate and writes the CA into the
# webhook configurations), PostgreSQL instead of MySQL, single replicas. All manifests are vendored; the
# images are pulled from ghcr.io (multi-arch, pinned by digest). Trials may be TrainJobs: when the Trainer CRD
# exists the controller starts watching TrainJobs at startup (course.yaml installs kubeflow-trainer first).
here="$KDRILL_HOME/base/components/katib"

kubectl apply -f "$here/crds.yaml" >/dev/null
crd_established() {
  local c
  for c in experiments suggestions trials; do
    [[ "$(kubectl get crd "$c.kubeflow.org" -o jsonpath='{.status.conditions[?(@.type=="Established")].status}' 2>/dev/null)" == True ]] || return 1
  done
}
wait_until 90 crd_established || die "the Katib CRDs were not established in time"

kubectl apply -f "$here/katib.yaml" -f "$here/webhooks.yaml" >/dev/null
kubectl -n kubeflow rollout status deploy/katib-postgres --timeout=300s >/dev/null || die "PostgreSQL did not start"
kubectl -n kubeflow rollout status deploy/katib-db-manager --timeout=300s >/dev/null || die "the Katib DB manager did not start"
kubectl -n kubeflow rollout status deploy/katib-controller --timeout=300s >/dev/null || die "the Katib controller did not start"

# The controller writes its CA into the webhook configurations a moment after it is ready; wait until the
# Experiment webhooks answer. The probe Experiment is invalid on purpose: a rejection from the webhook
# (or acceptance) shows it is serving, a connection or certificate error does not.
probe_up() {
  local out
  out="$(kubectl create --dry-run=server -f - 2>&1 <<'YAML'
apiVersion: kubeflow.org/v1beta1
kind: Experiment
metadata:
  name: kdrill-webhook-probe
  namespace: default
spec: {}
YAML
)"
  [[ "$out" != *"failed calling webhook"* && "$out" != *"no endpoints"* && "$out" != *"connection refused"* && "$out" != *"x509"* && "$out" != *"i/o timeout"* && "$out" != *"context deadline"* ]]
}
wait_until 180 probe_up || die "the Katib webhooks did not become ready"
info "katib v0.19.0 ready"
