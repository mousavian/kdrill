source "$KDRILL_HOME/courses/kubeflow-kserve/lib.sh"
I=flowers; P=flowers-predictor; T=flowers-transformer
spec() { jp $ISVC/$I "{.spec.predictor.$1}"; }

check "The runtime is still the platform's ClusterServingRuntime tiny-prod, container kserve-container" bash -c '[[ "$1" == kserve-container ]]' _ "$(jp $CSR/tiny-prod '{.spec.containers[0].name}')"
why "KServe looks for a container called kserve-container in a runtime."
check_eq "The model still comes from the store: s3://models/iris/v2" s3://models/iris/v2 "$(spec model.storageUri)"
check_eq "The storage endpoint in the Secret is MinIO's S3 port (minio:9000)" minio:9000 "$(jp secret/s3-credentials '{.metadata.annotations.serving\.kserve\.io/s3-endpoint}')"
check "The transformer container starts transformer.py" bash -c '[[ "$1" == *transformer.py* ]]' _ "$(jp $ISVC/$I '{.spec.transformer.containers[0].command}')"
check "The predictor scales between 1 and 2 replicas on CPU at 60 percent (min $(spec minReplicas), max $(spec maxReplicas), target $(spec scaleTarget))" bash -c \
  '[[ ( -z "$1" || "$1" == 1 ) && "$2" == 2 && "$3" == 60 && ( -z "$4" || "$4" == cpu ) ]]' _ "$(spec minReplicas)" "$(spec maxReplicas)" "$(spec scaleTarget)" "$(spec scaleMetric)"
rp="$(jp deploy/$P '{.spec.template.spec.containers[?(@.name=="kserve-container")].readinessProbe.httpGet.path}')"
check "The predictor's readiness probe asks whether the model is loaded (HTTP on a model-ready path; it is: ${rp:-the default TCP probe})" bash -c '[[ "$1" == /v1/models/flowers || "$1" == /v2/models/flowers/ready || "$1" == /v2/health/ready ]]' _ "$rp"
why "The model takes 10 s to load; the default probe only tests the port."
fail_fast
check "Deployment $P is owned by the InferenceService" owned_by_isvc deploy/$P $I
check "Deployment $T is owned by the InferenceService" owned_by_isvc deploy/$T $I

if ! wait_isvc $I 60; then
  check "InferenceService $I is Ready ($(isvc_why $I))" false
  why "Follow the chain: status and events, then the pods' init and model containers, then the transformer's logs"
  exit 1
fi
check "InferenceService $I is Ready" isvc_ready $I
check "status.address.url points at the transformer" bash -c '[[ "$1" == http://flowers-transformer.* ]]' _ "$(jp $ISVC/$I '{.status.address.url}')"
pod="$(pod_of $I)"
check_eq "The model was fetched by the storage initializer (exit code 0)" 0 "$(jp pod/${pod:-none} '{.status.initContainerStatuses[?(@.name=="storage-initializer")].state.terminated.exitCode}')"
mm='[[51,35,14,2],[60,29,45,15],[70,32,60,21]]'
got="$(v1 $T flowers "$mm" | sed -n 's/.*"predictions": *\[\([^]]*\)\].*/\1/p' | tr -d ' "' | tr ',' ' ')"
check_eq "Millimetres in, names out through the transformer" "setosa versicolor virginica" "$got"
check_eq "The answers come from model v2 (X-Model-Version)" v2 "$(call_hdr http://$T/v1/models/flowers:predict X-Model-Version "{\"instances\":$mm}")"
check_eq "The HPA exists and matches (max 2, target 60)" "2 60" "$(jp hpa/$P '{.spec.maxReplicas} {.spec.metrics[0].resource.target.averageUtilization}')"
fail_fast

# Roll the predictor (a new pod loads for 10 s) while clients call the service through the transformer.
stamp="$(date +%s)"
roll() {
  local rev; rev="$(jp deploy/$P '{.metadata.annotations.deployment\.kubernetes\.io/revision}')"
  kubectl patch $ISVC $I --type=merge -p "{\"spec\":{\"predictor\":{\"annotations\":{\"kdrill.dev/rollout\":\"$stamp\"}}}}" >/dev/null || return 1
  local end=$((SECONDS + 90))
  while (( SECONDS < end )); do
    [[ "$(jp deploy/$P '{.metadata.annotations.deployment\.kubernetes\.io/revision}')" != "$rev" ]] && break
    sleep 1
  done
  while (( SECONDS < end )); do
    rollout_done $P && { sleep 15; return 0; }
    sleep 2
  done
  return 1
}
traffic_during 110 "http://$T/v1/models/flowers:predict" "{\"instances\":$mm}" roll
roll_rc=$?
check "A rollout of the predictor completed within 90 s" test $roll_rc -eq 0
check "At least 50 requests were sent during the rollout ($TD_N)" test "$TD_N" -ge 50
check_eq "Not one of them failed (non-200 answers during the rollout)" 0 "$TD_BAD"
why "A pod that is Ready before its model is loaded answers 503."
