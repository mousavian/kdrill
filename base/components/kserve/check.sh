# Exit 0 when the component is installed and healthy; kdrill reinstalls it otherwise.
kubectl -n kserve get deploy kserve-controller-manager >/dev/null
# a pod restarting right now is not a missing component: give it a minute
kubectl -n kserve wait deploy/kserve-controller-manager --for=condition=Available --timeout=60s >/dev/null
kubectl get crd inferenceservices.serving.kserve.io >/dev/null
kubectl -n kserve get secret kserve-webhook-server-cert >/dev/null
