source "$KDRILL_HOME/courses/kubeflow-kserve/lib.sh"
I=iris; T=iris-transformer; P=iris-predictor

check "The InferenceService has a transformer with a container" bash -c '[[ -n "$1" ]]' _ "$(jp $ISVC/$I '{.spec.transformer.containers[0].image}')"
why "kubectl apply -f manifests/isvc-transformer.yaml (after fixing it)"
check_eq "The predictor is unchanged: model v2 from the volume" pvc://models/iris/v2 "$(jp $ISVC/$I '{.spec.predictor.model.storageUri}')"
check "The transformer container runs /app/transformer.py (command)" bash -c '[[ "$1" == *transformer.py* ]]' _ "$(jp $ISVC/$I '{.spec.transformer.containers[0].command}')"
why "The image's entry point is the model server. A transformer container must start the transformer program: set command."
check "Deployment $T is owned by the InferenceService" owned_by_isvc deploy/$T $I
check "Deployment $P is owned by the InferenceService" owned_by_isvc deploy/$P $I

fail_fast
if ! wait_isvc $I 45; then
  check "InferenceService $I is Ready ($(isvc_why $I))" false
  why "kubectl get pods; kubectl logs deploy/$T"
  exit 1
fi
check "InferenceService $I is Ready" isvc_ready $I
url="$(jp $ISVC/$I '{.status.address.url}')"
check "status.address.url, the address clients use, points at the transformer ($url)" bash -c '[[ "$1" == http://iris-transformer.* ]]' _ "$url"

mm='[[51,35,14,2],[60,29,45,15],[70,32,60,21]]'      # millimetres: setosa, versicolor, virginica
got="$(v1 $T iris "$mm" | sed -n 's/.*"predictions": *\[\([^]]*\)\].*/\1/p' | tr -d ' "' | tr ',' ' ')"
check_eq "Millimetres in, class names out: the three sample flowers through the transformer" "setosa versicolor virginica" "$got"
why "kubectl exec client -- curl -s -d '{\"instances\":[[51,35,14,2]]}' http://iris-transformer/v1/models/iris:predict"
raw="$(v1_preds $P iris "[[51,35,14,2]]")"
check "The predictor alone, sent millimetres, gets it wrong (class $raw, not 0): the conversion really happens in the transformer" bash -c '[[ "$1" != 0 ]]' _ "$raw"

count() { call_raw http://$P/metrics | sed -n 's/^tiny_model_requests_total \([0-9]*\).*/\1/p'; }
before="$(count)"
for i in 1 2 3 4 5; do v1 $T iris "$mm" >/dev/null; done
after="$(count)"
check "Every request through the transformer reached the predictor (its request counter went from ${before:-?} to ${after:-?}; 5 expected)" bash -c '(( $2 - $1 >= 5 ))' _ "${before:-0}" "${after:-0}"
