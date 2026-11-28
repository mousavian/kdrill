source "$KDRILL_HOME/courses/kubeflow-kserve/lib.sh"

check "ranker: model tinyml from pvc://models/iris/v2" bash -c '[[ "$1" == tinyml && "$2" == pvc://models/iris/v2 ]]' _ "$(jp $ISVC/ranker '{.spec.predictor.model.modelFormat.name}')" "$(jp $ISVC/ranker '{.spec.predictor.model.storageUri}')"
check "scorer: model tinyml from pvc://models/iris/v1" bash -c '[[ "$1" == tinyml && "$2" == pvc://models/iris/v1 ]]' _ "$(jp $ISVC/scorer '{.spec.predictor.model.modelFormat.name}')" "$(jp $ISVC/scorer '{.spec.predictor.model.storageUri}')"
check "tagger: model tinyml from the S3 bucket models (s3://models/iris/v1) as models-reader" bash -c '[[ "$1" == tinyml && "$2" == s3://models/iris/v1 && "$3" == models-reader ]]' _ "$(jp $ISVC/tagger '{.spec.predictor.model.modelFormat.name}')" "$(jp $ISVC/tagger '{.spec.predictor.model.storageUri}')" "$(jp $ISVC/tagger '{.spec.predictor.serviceAccountName}')"
check "viewer exists as a model tinyml from pvc://models/iris/v2 with minReplicas <= maxReplicas, maxReplicas >= 2" bash -c \
  '[[ "$1" == pvc://models/iris/v2 && -n "$2" ]] && (( ${3:-1} <= $2 && $2 >= 2 ))' _ "$(jp $ISVC/viewer '{.spec.predictor.model.storageUri}')" "$(jp $ISVC/viewer '{.spec.predictor.maxReplicas}')" "$(jp $ISVC/viewer '{.spec.predictor.minReplicas}')"
why "kubectl apply -f manifests/viewer.yaml is refused: read why. Then fix the file."
fail_fast

end=$((SECONDS + 50))
while (( SECONDS < end )); do
  all=1; for s in ranker scorer tagger viewer; do isvc_ready $s || all=0; done
  (( all == 1 )) && break; sleep 3
done
for s in ranker scorer tagger viewer; do
  check "$s is Ready" isvc_ready $s
  why "$(isvc_why $s)"
done
fail_fast
check_eq "ranker answers model v2" v2 "$(version_via ranker-predictor ranker "$SAMPLE")"
check_eq "scorer answers model v1" v1 "$(version_via scorer-predictor scorer "$SAMPLE")"
check_eq "tagger answers model v1" v1 "$(version_via tagger-predictor tagger "$SAMPLE")"
check_eq "viewer answers model v2" v2 "$(version_via viewer-predictor viewer "$SAMPLE")"
pod="$(pod_of tagger)"
check_eq "tagger's storage-initializer ran and finished" 0 "$(jp pod/${pod:-none} '{.status.initContainerStatuses[?(@.name=="storage-initializer")].state.terminated.exitCode}')"

check "ConfigMap diagnosis exists" kubectl get configmap diagnosis
why "kubectl create configmap diagnosis --from-literal=ranker=... --from-literal=scorer=... --from-literal=tagger=... --from-literal=viewer=...  (values: admission | status | init-container | container)"
kubectl get configmap diagnosis >/dev/null 2>&1 || exit 1
d() { jp configmap/diagnosis "{.data.$1}"; }
check_eq "diagnosis.ranker: where did the missing model show up?" container "$(d ranker)"
why "The model container's log said what it could not find."
check_eq "diagnosis.scorer: where did the unknown model format show up?" status "$(d scorer)"
why "No pod ever existed; the controller said it in the InferenceService status and its events."
check_eq "diagnosis.tagger: where did the bucket error show up?" init-container "$(d tagger)"
check_eq "diagnosis.viewer: where did the replica range error show up?" admission "$(d viewer)"
