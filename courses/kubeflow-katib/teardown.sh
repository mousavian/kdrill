# Runs on `kdrill course stop kubeflow-katib`, before the components are removed.
# Experiments (with their Suggestions, Trials and Jobs) go first, while the Katib controller still runs: Trials carry
# a finalizer that deletes their rows in the database. Then TrainJobs and runtimes (the Trainer controller still
# runs) and the cluster-scoped Kueue objects a lesson left behind (label kdrill.dev/lesson=kubeflow-katib.*).
source "$KDRILL_HOME/courses/kubeflow-katib/lib.sh"
kubectl delete "$EXP" --all -A --ignore-not-found --timeout=90s >/dev/null 2>&1 || true
for o in $(kubectl get "$TRIAL,$SUG,$EXP" -A -o jsonpath='{range .items[*]}{.kind}/{.metadata.name}/{.metadata.namespace}{"\n"}{end}' 2>/dev/null); do
  kind="${o%%/*}"; rest="${o#*/}"
  kubectl patch "$kind.kubeflow.org" "${rest%%/*}" -n "${rest#*/}" --type=merge -p '{"metadata":{"finalizers":null}}' >/dev/null 2>&1 || true
done
kubectl delete "$TJ" --all -A --ignore-not-found --timeout=90s >/dev/null 2>&1 || true
kubectl delete trainingruntime.trainer.kubeflow.org --all -A --ignore-not-found --timeout=30s >/dev/null 2>&1 || true
kubectl delete clustertrainingruntime.trainer.kubeflow.org --all --ignore-not-found --timeout=30s >/dev/null 2>&1 || true
for kind in clusterqueues.kueue.x-k8s.io resourceflavors.kueue.x-k8s.io workloadpriorityclasses.kueue.x-k8s.io; do
  for obj in $(kubectl get "$kind" -o jsonpath='{range .items[*]}{.metadata.name}={.metadata.labels.kdrill\.dev/lesson}{"\n"}{end}' 2>/dev/null \
               | awk -F= '$2 ~ /^kubeflow-katib\./ {print $1}'); do
    kubectl delete "$kind" "$obj" --ignore-not-found --timeout=60s >/dev/null 2>&1 || true
  done
done
info "kubeflow-katib course torn down"
