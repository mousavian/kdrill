source "$KDRILL_HOME/courses/kubeflow-kserve/lib.sh"
I=iris; SVC=iris-predictor

check_eq "The InferenceService asks for protocol v2" v2 "$(jp $ISVC/$I '{.spec.predictor.model.protocolVersion}')"
check "The runtime tiny offers both v1 and v2 (protocolVersions)" bash -c '[[ " $1 " == *" v1 "* && " $1 " == *" v2 "* ]]' _ "$(jp $SR/tiny '{.spec.protocolVersions[*]}')"
why "A runtime that does not list the requested protocol is not a candidate: the service stays 'no runtime found'."

fail_fast
if ! wait_isvc $I 45; then
  check "InferenceService $I is Ready ($(isvc_why $I))" false
  why "kubectl describe isvc $I; kubectl get isvc $I -o jsonpath='{.status.modelStatus}'"
  exit 1
fi
check "InferenceService $I is Ready" isvc_ready $I
check_eq "v2 server health: GET /v2/health/ready is 200" 200 "$(call_code http://$SVC/v2/health/ready)"
check_eq "v2 model ready: GET /v2/models/$I/ready is 200" 200 "$(call_code http://$SVC/v2/models/$I/ready)"
check_eq "v1 model ready: GET /v1/models/$I is 200" 200 "$(call_code http://$SVC/v1/models/$I)"
check_eq "v2 infer returns the model's prediction for the border sample (class 1)" 1 "$(v2_preds $SVC $I '[1,4]' '[6.3,2.9,5.0,1.7]')"
check_eq "v2 infer names the model version in its reply" v2 "$(v2_infer $SVC $I '[1,4]' '[6.3,2.9,5.0,1.7]' | sed -n 's/.*"model_version": *"\([^"]*\)".*/\1/p')"
check_eq "v1 predict still answers on the same service (class 1)" 1 "$(v1_preds $SVC $I "$BORDER")"

meta="$(call_raw http://$SVC/v2/models/$I)"
want_in="$(printf '%s' "$meta" | sed -n 's/.*"inputs": *\[{"name": *"\([^"]*\)".*/\1/p')"
want_out="$(printf '%s' "$meta" | sed -n 's/.*"outputs": *\[{"name": *"\([^"]*\)".*/\1/p')"
want_feat="$(printf '%s' "$meta" | sed -n 's/.*"inputs".*"shape": *\[-1, *\([0-9]*\)\].*/\1/p')"
want_ver="$(printf '%s' "$meta" | sed -n 's/.*"versions": *\["\([^"]*\)".*/\1/p')"
want_plat="$(printf '%s' "$meta" | sed -n 's/.*"platform": *"\([^"]*\)".*/\1/p')"
check "ConfigMap contract exists" kubectl get configmap contract
why "kubectl create configmap contract --from-literal=input=... --from-literal=output=... --from-literal=features=... --from-literal=version=... --from-literal=platform=..."
kubectl get configmap contract >/dev/null 2>&1 || exit 1
cm() { jp configmap/contract "{.data.$1}"; }
check_eq "contract.input is the name of the model's input tensor (from GET /v2/models/$I)" "$want_in" "$(cm input)"
check_eq "contract.output is the name of the output tensor" "$want_out" "$(cm output)"
check_eq "contract.features is the number of features per instance" "$want_feat" "$(cm features)"
check_eq "contract.version is the model version" "$want_ver" "$(cm version)"
check_eq "contract.platform is the platform the metadata reports" "$want_plat" "$(cm platform)"
