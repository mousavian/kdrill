source "$KDRILL_HOME/courses/kubeflow-kserve/lib.sh"
I=iris; D=iris-predictor; SVC=iris-predictor
res() { jp deploy/$D "{.spec.template.spec.containers[?(@.name==\"kserve-container\")].resources.$1}"; }

lim="$(to_mi "$(res limits.memory)")"; req="$(to_mi "$(res requests.memory)")"
check "The memory limit fits the model: between 400 Mi and 640 Mi (it is ${lim} Mi)" bash -c '(( $1 >= 400 && $1 <= 640 ))' _ "$lim"
why "The model holds 300 MB plus the server's own memory. Above 2x the need is waste: it is what the node must reserve."
check "The memory request is at least what the model holds (300 Mi; it is ${req} Mi)" bash -c '(( $1 >= 300 && $1 <= $2 ))' _ "$req" "$lim"
rp="$(jp deploy/$D '{.spec.template.spec.containers[?(@.name=="kserve-container")].readinessProbe.httpGet.path}')"
check "The readiness probe asks the server whether the model is loaded (an HTTP probe on a model-ready path; it is: ${rp:-the default TCP probe})" bash -c '[[ "$1" == /v1/models/iris || "$1" == /v2/models/iris/ready || "$1" == /v2/health/ready ]]' _ "$rp"
why "The default probe only checks that port 8080 accepts connections, which is true while the model is still loading. GET /v1/models/iris answers 503 until it is ready."

fail_fast
if ! wait_isvc $I 70; then
  check "InferenceService $I is Ready ($(isvc_why $I))" false
  why "kubectl describe pod -l serving.kserve.io/inferenceservice=$I | grep -i -A4 'last state'   (OOMKilled?)"
  exit 1
fi
check "InferenceService $I is Ready" isvc_ready $I
pod="$(pod_of $I)"
check "The pod has not been OOM-killed" bash -c '[[ "$1" != *OOMKilled* ]]' _ "$(jp pod/${pod:-none} '{.status.containerStatuses[*].lastState.terminated.reason}')"
check_eq "It answers with model v1" v1 "$(version_via $SVC $I "$SAMPLE")"

# Roll the service: a new pod starts and loads for 15 s. No request may fail meanwhile.
stamp="$(date +%s)"
roll() {
  local rev; rev="$(jp deploy/$D '{.metadata.annotations.deployment\.kubernetes\.io/revision}')"
  kubectl patch $ISVC $I --type=merge -p "{\"spec\":{\"predictor\":{\"annotations\":{\"kdrill.dev/rollout\":\"$stamp\"}}}}" >/dev/null || return 1
  local end=$((SECONDS + 90))
  # first the Deployment must start a new revision, then finish it
  while (( SECONDS < end )); do
    [[ "$(jp deploy/$D '{.metadata.annotations.deployment\.kubernetes\.io/revision}')" != "$rev" ]] && break
    sleep 1
  done
  while (( SECONDS < end )); do
    # keep measuring 20 s after the rollout is done: a model that is still loading shows up as 503s
    rollout_done $D && { sleep 20; return 0; }
    sleep 2
  done
  return 1
}
traffic_during 110 "http://$SVC/v1/models/$I:predict" "{\"instances\":$BORDER}" roll
roll_rc=$?
check "A rollout (new pod, 15 s load time) completed within 90 s" test $roll_rc -eq 0
check "At least 50 requests were sent during the rollout ($TD_N)" test "$TD_N" -ge 50
check_eq "Not one of them failed (non-200 answers during the rollout)" 0 "$TD_BAD"
why "While the new pod loads, its port is open but the model answers 503. Only a probe on the model-ready path keeps it out of the Service."
