# Runs on `kdrill course stop kubeflow-kserve`, before the components are removed.
# InferenceServices, graphs and runtimes go first, while the KServe controller still runs (it owns their finalizers,
# Deployments, Services and HPAs); the engine removes the components in course.yaml order.
source "$KDRILL_HOME/courses/kubeflow-kserve/lib.sh"
kubectl delete "$ISVC,$IG" --all -A --ignore-not-found --timeout=90s >/dev/null 2>&1 || true
kubectl delete "$SR" --all -A --ignore-not-found --timeout=30s >/dev/null 2>&1 || true
kubectl delete "$CSR" --all --ignore-not-found --timeout=30s >/dev/null 2>&1 || true
info "kubeflow-kserve course torn down"
