# Remove KServe completely. Order: custom resources (while the controller still runs: it owns the finalizers and
# the Deployments/Services/HPAs of every InferenceService) -> controller -> webhook configurations -> CRDs.
# The webhook configurations go before the CRDs: with failurePolicy Fail and no controller behind them they would
# block every InferenceService request and every Pod labelled serving.kserve.io/inferenceservice.
set +e
KINDS="inferenceservices.serving.kserve.io trainedmodels.serving.kserve.io inferencegraphs.serving.kserve.io servingruntimes.serving.kserve.io"
for k in $KINDS; do
  kubectl delete "$k" --all -A --ignore-not-found --timeout=90s >/dev/null 2>&1
done
kubectl delete clusterservingruntimes.serving.kserve.io --all --ignore-not-found --timeout=60s >/dev/null 2>&1
for k in $KINDS; do
  for o in $(kubectl get "$k" -A -o jsonpath='{range .items[*]}{.metadata.namespace}/{.metadata.name}{"\n"}{end}' 2>/dev/null); do
    kubectl patch "$k" "${o#*/}" -n "${o%/*}" --type=merge -p '{"metadata":{"finalizers":null}}' >/dev/null 2>&1
  done
done
for o in $(kubectl get clusterservingruntimes.serving.kserve.io -o name 2>/dev/null); do
  kubectl patch "$o" --type=merge -p '{"metadata":{"finalizers":null}}' >/dev/null 2>&1
done
kubectl delete deploy kserve-controller-manager -n kserve --ignore-not-found --timeout=60s >/dev/null 2>&1
for w in inferenceservice.serving.kserve.io; do
  kubectl delete mutatingwebhookconfiguration "$w" --ignore-not-found >/dev/null 2>&1
done
for w in inferenceservice clusterservingruntime inferencegraph servingruntime trainedmodel; do
  kubectl delete validatingwebhookconfiguration "$w.serving.kserve.io" --ignore-not-found >/dev/null 2>&1
done
kubectl delete -f "$KDRILL_HOME/base/components/kserve/controller.yaml" --ignore-not-found --wait=false >/dev/null 2>&1
kubectl delete crd inferenceservices.serving.kserve.io servingruntimes.serving.kserve.io clusterservingruntimes.serving.kserve.io \
  clusterstoragecontainers.serving.kserve.io trainedmodels.serving.kserve.io inferencegraphs.serving.kserve.io --ignore-not-found --timeout=120s >/dev/null 2>&1
kubectl delete ns kserve --ignore-not-found --timeout=120s >/dev/null 2>&1
info "kserve removed"
