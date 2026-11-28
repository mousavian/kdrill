source "$KDRILL_HOME/courses/kubeflow-kserve/lib.sh"
lesson_prep
models_up
KS_RT_AUTOSELECT=true KS_RT_PRIORITY=1 KS_RT_LABELS='    kdrill.dev/runtime: tiny-shared' KS_RT_ENV='    - {name: SERVED_BY, value: platform}' \
  tiny_runtime_yaml tiny-shared ClusterServingRuntime | kubectl apply -f - >/dev/null
kubectl apply -f - >/dev/null <<YAML
apiVersion: serving.kserve.io/v1beta1
kind: InferenceService
metadata: {name: iris-std}
spec:
  predictor:
    model:
      modelFormat: {name: tinyml}
      storageUri: pvc://models/iris/v1
YAML
wait_isvc_quiet() { isvc_ready iris-std; }
wait_until 90 wait_isvc_quiet || info "(iris-std is not Ready yet; give it a moment)"
info "iris-std runs on the ClusterServingRuntime tiny-shared; manifests/ has drafts of tiny-debug and iris-debug"
