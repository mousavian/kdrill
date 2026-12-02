# Exit 0 when the component is installed and healthy; kdrill reinstalls it otherwise.
kubectl -n kubeflow get deploy katib-controller katib-db-manager katib-postgres >/dev/null
# a pod restarting right now is not a missing component: give it a minute
kubectl -n kubeflow wait deploy/katib-controller deploy/katib-db-manager deploy/katib-postgres --for=condition=Available --timeout=60s >/dev/null
kubectl get crd experiments.kubeflow.org >/dev/null
