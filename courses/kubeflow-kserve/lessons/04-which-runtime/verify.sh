source "$KDRILL_HOME/courses/kubeflow-kserve/lib.sh"
D=iris-debug; S=iris-std

served_by() { call_hdr "http://$1-predictor/v1/models/$1:predict" X-Served-By "{\"instances\":$SAMPLE}"; }

check "The platform's ClusterServingRuntime tiny-shared is untouched (SERVED_BY=platform, still auto-selected)" bash -c \
  '[[ "$1" == platform && "$2" == true ]]' _ "$(jp $CSR/tiny-shared '{.spec.containers[0].env[?(@.name=="SERVED_BY")].value}')" "$(jp $CSR/tiny-shared '{.spec.supportedModelFormats[0].autoSelect}')"
check "ServingRuntime tiny-debug exists in the namespace" kubectl get $SR tiny-debug
why "kubectl apply -f manifests/runtime-debug.yaml"
kubectl get $SR tiny-debug >/dev/null 2>&1 || exit 1
check_eq "tiny-debug sets SERVED_BY=debug" debug "$(jp $SR/tiny-debug '{.spec.containers[0].env[?(@.name=="SERVED_BY")].value}')"
check "tiny-debug is NOT auto-selected for tinyml (autoSelect false or absent)" bash -c '[[ "$1" != true ]]' _ "$(jp $SR/tiny-debug '{.spec.supportedModelFormats[?(@.name=="tinyml")].autoSelect}')"
why "A namespaced runtime that matches a format is tried before every cluster runtime: it would take over all tinyml services of the namespace."
check "InferenceService $D exists and names its runtime (spec.predictor.model.runtime: tiny-debug)" bash -c '[[ "$1" == tiny-debug ]]' _ "$(jp $ISVC/$D '{.spec.predictor.model.runtime}')"
why "kubectl apply -f manifests/iris-debug.yaml, with the runtime named"

fail_fast
check "$D is Ready" wait_isvc $D 40
why "$(isvc_why $D)"
check_eq "$D answers from the debug runtime (X-Served-By header)" debug "$(served_by $D)"
check_eq "$D's pod carries the runtime's label (kdrill.dev/runtime=tiny-debug)" tiny-debug "$(jp pod/$(pod_of $D) '{.metadata.labels.kdrill\.dev/runtime}')"
check "$S is Ready" isvc_ready $S
check_eq "$S is still served by the platform runtime" platform "$(served_by $S)"

# A brand-new service, with no runtime named, must land on the platform runtime too.
kubectl apply -f - >/dev/null 2>&1 <<YAML
apiVersion: serving.kserve.io/v1beta1
kind: InferenceService
metadata: {name: kd-probe}
spec:
  predictor:
    model:
      modelFormat: {name: tinyml}
      storageUri: pvc://models/iris/v1
YAML
wait_isvc kd-probe 45 || true
probe="$(served_by kd-probe)"
kubectl delete $ISVC kd-probe --ignore-not-found --wait=false >/dev/null 2>&1
check_eq "A new tinyml service (kd-probe, created and removed by verify) is served by the platform runtime" platform "$probe"
why "tiny-debug must not be picked automatically; only a service that names it should use it."
