source "$KDRILL_HOME/courses/kubeflow-kserve/lib.sh"
I=iris; D=iris-predictor
spec() { jp $ISVC/$I "{.spec.predictor.$1}"; }
loadgen() { kubectl scale deploy loadgen --replicas="$1" >/dev/null 2>&1; }

mx="$(spec maxReplicas)"; mn="$(spec minReplicas)"; tg="$(spec scaleTarget)"; sm="$(spec scaleMetric)"
check "maxReplicas is 3 (it is: ${mx:-unset})" bash -c '[[ "$1" == 3 ]]' _ "$mx"
check "minReplicas is 1 (it is: ${mn:-unset}; the HPA of Standard mode cannot go below 1, and a higher minimum is no scaling)" bash -c '[[ -z "$1" || "$1" == 1 ]]' _ "$mn"
check "scaleMetric is cpu (it is: ${sm:-default})" bash -c '[[ -z "$1" || "$1" == cpu ]]' _ "$sm"
check "scaleTarget is 50 percent (it is: ${tg:-unset, so the 80 percent default})" bash -c '[[ "$1" == 50 ]]' _ "$tg"
why "scaleTarget is the target average CPU utilization, as a percentage of the container's CPU request."

fail_fast
check "InferenceService $I is Ready" wait_isvc $I 40
check "KServe made the HorizontalPodAutoscaler $D and owns it" owned_by_isvc hpa/$D $I
check_eq "The HPA's maximum is the service's maxReplicas" 3 "$(jp hpa/$D '{.spec.maxReplicas}')"
check_eq "The HPA's CPU target is 50 percent of the request" 50 "$(jp hpa/$D '{.spec.metrics[?(@.type=="Resource")].resource.target.averageUtilization}')"
check "metrics-server answers for the pod (kubectl top pod)" wait_until 60 bash -c "kubectl top pod -l serving.kserve.io/inferenceservice=$I --no-headers | grep -q ."
fail_fast

# Load: scale the generator up and wait for more replicas. (The HPA samples every 15 s; allow about 100 s.)
ready_pods() { jp deploy/$D '{.status.readyReplicas}'; }
start="$(ready_pods)"
loadgen 1
end=$((SECONDS + 110)); got=0
while (( SECONDS < end )); do
  r="$(ready_pods)"; [[ "${r:-0}" -ge 2 ]] && { got=$r; break; }
  sleep 3
done
util="$(jp hpa/$D '{.status.currentMetrics[0].resource.current.averageUtilization}')"
loadgen 0
check "Under load the service scaled up to at least 2 ready replicas (it had ${start:-0}, now ${got})" test "${got:-0}" -ge 2
why "kubectl get hpa $D -w   while the load runs. Is it measuring (TARGETS not <unknown>)? Is maxReplicas above 1?"
check "No more replicas than maxReplicas ($(jp deploy/$D '{.spec.replicas}'))" bash -c '(( $(kubectl get deploy '$D' -o jsonpath="{.spec.replicas}") <= 3 ))'
info "load generator stopped (CPU was ${util:-?} percent of the request); the HPA scales back down after its stabilization window"
