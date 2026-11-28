source "$KDRILL_HOME/courses/kubeflow-kserve/lib.sh"
S=iris; C=iris-v2; G=iris-split

check_eq "iris (stable) serves model v1 from the volume" pvc://models/iris/v1 "$(jp $ISVC/$S '{.spec.predictor.model.storageUri}')"
check "iris has no canaryTrafficPercent (the field does nothing here)" bash -c '[[ -z "$1" ]]' _ "$(jp $ISVC/$S '{.spec.predictor.canaryTrafficPercent}')"
why "Remove it and put the stable model back: the split is done elsewhere."
check "InferenceService $C exists and serves model v2" bash -c '[[ "$1" == pvc://models/iris/v2 ]]' _ "$(jp $ISVC/$C '{.spec.predictor.model.storageUri}')"
check "InferenceGraph $G exists" kubectl get $IG $G
why "kubectl explain inferencegraph.spec.nodes; the root node of a graph is called root."
kubectl get $IG $G >/dev/null 2>&1 || exit 1
check_eq "The root node is a Splitter" Splitter "$(jp $IG/$G '{.spec.nodes.root.routerType}')"
w1="$(jp $IG/$G '{.spec.nodes.root.steps[?(@.serviceName=="iris")].weight}')"
w2="$(jp $IG/$G '{.spec.nodes.root.steps[?(@.serviceName=="iris-v2")].weight}')"
check "It has two steps: iris with weight ${w1:-?} and iris-v2 with weight ${w2:-?}, adding up to 100, iris-v2 getting 10 to 20" bash -c \
  '[[ "$1" =~ ^[0-9]+$ && "$2" =~ ^[0-9]+$ ]] && (( $1 + $2 == 100 && $2 >= 10 && $2 <= 20 ))' _ "$w1" "$w2"

fail_fast
check "iris is Ready" wait_isvc $S 45
check "iris-v2 is Ready" wait_isvc $C 45
check "The graph is Ready" bash -c "[[ \"\$(kubectl get $IG $G -o jsonpath='{.status.conditions[?(@.type==\"Ready\")].status}')\" == True ]]"
fail_fast
check_eq "iris itself still answers model v1 (the border sample is class 2)" "2" "$(v1_preds iris-predictor iris "$BORDER")"
check_eq "iris-v2 answers model v2 (class 1)" "1" "$(v1_preds iris-v2-predictor iris-v2 "$BORDER")"

counts="$(count_versions 200 "http://$G/" "{\"instances\":$BORDER}")"
n1="$(echo "$counts" | awk '$2=="v1"{print $1}')"; n2="$(echo "$counts" | awk '$2=="v2"{print $1}')"
n1="${n1:-0}"; n2="${n2:-0}"
check "200 requests through the graph: both models answered (v1: $n1, v2: $n2)" bash -c '(( $1 + $2 >= 190 && $1 > 0 && $2 > 0 ))' _ "$n1" "$n2"
why "kubectl logs deploy/iris-split; the router calls each service at /v1/models/<service name>:predict."
share=$(( n2 * 100 / (n1 + n2 + 1) ))
check "The measured share of v2 (${share} percent) is near its weight (${w2:-?}), within 12 points" bash -c '(( $1 >= $2 - 12 && $1 <= $2 + 12 ))' _ "$share" "${w2:-0}"
