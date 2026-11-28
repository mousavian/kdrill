source "$KDRILL_HOME/courses/kubeflow-kserve/lib.sh"
I=iris; R=tiny

check "ServingRuntime $R exists in the namespace" kubectl get $SR $R
why "kubectl apply -f manifests/runtime.yaml (after fixing it)"
kubectl get $SR $R >/dev/null 2>&1 || exit 1
check_eq "The runtime's container is called kserve-container (the name KServe looks for)" kserve-container "$(jp $SR/$R '{.spec.containers[0].name}')"
check_eq "The tinyml format is auto-selected" true "$(jp $SR/$R '{.spec.supportedModelFormats[?(@.name=="tinyml")].autoSelect}')"
why "Without autoSelect: true a runtime is used only when an InferenceService names it in spec.predictor.model.runtime."
check "The runtime passes the service name to the server as --model_name={{.Name}}" bash -c '[[ "$1" == *"--model_name={{.Name}}"* ]]' _ "$(jp $SR/$R '{.spec.containers[0].args}')"
check "The InferenceService describes a model, not a container (no spec.predictor.containers)" bash -c '[[ -z "$1" ]]' _ "$(jp $ISVC/$I '{.spec.predictor.containers}')"
check_eq "The model is the retrained one: storageUri pvc://models/iris/v2" pvc://models/iris/v2 "$(jp $ISVC/$I '{.spec.predictor.model.storageUri}')"

fail_fast
if ! wait_isvc $I 40; then
  check "InferenceService $I is Ready ($(isvc_why $I))" false
  why "kubectl describe isvc $I; kubectl get events; kubectl logs deploy/$I-predictor"
  exit 1
fi
check "InferenceService $I is Ready" isvc_ready $I
args="$(deploy_args $I-predictor)"
check "The pod really runs the runtime's container: --model_name=$I, no --builtin" bash -c '[[ "$1" == *"--model_name=iris"* && "$1" != *"--builtin"* ]]' _ "$args"
pod="$(pod_of $I)"
check "The model file arrived in /mnt/models of the pod" kubectl exec "${pod:-none}" -c kserve-container -- test -f /mnt/models/model.json
check_eq "The server reports model version v2 (from the PVC, not the built-in model)" v2 "$(version_via $I-predictor $I "$SAMPLE")"
check_eq "The border sample is class 1 under the v2 model (v1 says 2)" 1 "$(v1_preds $I-predictor $I "$BORDER")"
