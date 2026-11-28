source "$KDRILL_HOME/courses/kubeflow-kserve/lib.sh"
I=iris

check "InferenceService $I exists" kubectl get $ISVC $I
why "kubectl apply -f manifests/isvc.yaml"
kubectl get $ISVC $I >/dev/null 2>&1 || exit 1
check_eq "KServe runs it in Standard mode (plain Deployment, no Knative)" Standard "$(jp $ISVC/$I '{.status.deploymentMode}')"
check "Deployment $I-predictor is owned by the InferenceService" owned_by_isvc deploy/$I-predictor $I
why "KServe must create the Deployment. If you made one by hand, delete it and let the InferenceService do it."
check "Service $I-predictor is owned by the InferenceService" owned_by_isvc service/$I-predictor $I
check "KServe created the autoscaler (HorizontalPodAutoscaler $I-predictor)" kubectl get hpa $I-predictor
check_eq "The container is kserve-container running the tiny-model image" "kserve-container kdrill.local/tiny-model:0.1.0" \
  "$(jp $ISVC/$I '{.spec.predictor.containers[0].name} {.spec.predictor.containers[0].image}')"

fail_fast
if ! wait_isvc $I 25; then
  check "InferenceService $I is Ready ($(isvc_why $I))" false
  why "kubectl get pods; kubectl logs deploy/$I-predictor   (the Ready condition follows the pod)"
  exit 1
fi
check "InferenceService $I is Ready" isvc_ready $I
check_eq "status.address.url is the in-cluster address of the predictor Service" "http://$I-predictor.$KDRILL_NS.svc.cluster.local" "$(jp $ISVC/$I '{.status.address.url}')"
want="$(v1_preds iris-today iris "$SAMPLE")"
check_eq "The three sample flowers are classified like iris-today does (0 1 2)" "$want" "$(v1_preds $I-predictor iris "$SAMPLE")"
check_eq "The reply carries a model version from the model server" builtin "$(version_via $I-predictor iris "$SAMPLE")"
