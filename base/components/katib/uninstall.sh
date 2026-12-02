# Remove Katib completely. Order: custom resources (while the controller still runs: it owns the finalizers,
# Suggestion Deployments/Services and Trial jobs) -> webhook configurations -> controller and database -> CRDs.
# The webhook configurations go before the controller: they are failurePolicy Fail, and the pod mutator would
# block every Pod in a namespace labelled katib.kubeflow.org/metrics-collector-injection while no controller answers.
set +e
KINDS="experiments.kubeflow.org suggestions.kubeflow.org trials.kubeflow.org"
for k in $KINDS; do
  kubectl delete "$k" --all -A --ignore-not-found --timeout=90s >/dev/null 2>&1
done
for k in $KINDS; do
  for o in $(kubectl get "$k" -A -o jsonpath='{range .items[*]}{.metadata.namespace}/{.metadata.name}{"\n"}{end}' 2>/dev/null); do
    kubectl patch "$k" "${o#*/}" -n "${o%/*}" --type=merge -p '{"metadata":{"finalizers":null}}' >/dev/null 2>&1
  done
done
kubectl delete mutatingwebhookconfiguration katib.kubeflow.org --ignore-not-found >/dev/null 2>&1
kubectl delete validatingwebhookconfiguration katib.kubeflow.org --ignore-not-found >/dev/null 2>&1
kubectl delete deploy katib-controller katib-db-manager katib-postgres -n kubeflow --ignore-not-found --timeout=60s >/dev/null 2>&1
kubectl delete -f "$KDRILL_HOME/base/components/katib/katib.yaml" --ignore-not-found --wait=false >/dev/null 2>&1
kubectl delete crd experiments.kubeflow.org suggestions.kubeflow.org trials.kubeflow.org --ignore-not-found --timeout=90s >/dev/null 2>&1
kubectl delete ns kubeflow --ignore-not-found --timeout=120s >/dev/null 2>&1
info "katib removed"
