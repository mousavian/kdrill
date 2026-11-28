source "$KDRILL_HOME/courses/kubeflow-kserve/lib.sh"
I=chat; SVC=chat-predictor

check "The runtime takes the model name from the service (an argument with {{.Name}})" bash -c '[[ "$1" == *"{{.Name}}"* ]]' _ "$(jp $SR/sim-llm '{.spec.containers[0].args}')"
why "A runtime is shared by many services: --model={{.Name}} makes each serve under its own InferenceService name."
check "The InferenceService is a model on the runtime (no custom containers)" bash -c '[[ -z "$1" ]]' _ "$(jp $ISVC/$I '{.spec.predictor.containers}')"

fail_fast
if ! wait_isvc $I 45; then
  check "InferenceService $I is Ready ($(isvc_why $I))" false
  why "kubectl get pods; kubectl describe pod -l serving.kserve.io/inferenceservice=$I | grep -i -A2 readiness   (which port does KServe probe, which port does the server listen on?)"
  exit 1
fi
check "InferenceService $I is Ready" isvc_ready $I
check "GET /v1/models lists the model \"$I\"" bash -c '[[ "$1" == *\"id\":\"chat\"* ]]' _ "$(call_raw http://$SVC/v1/models)"
body='{"model":"chat","messages":[{"role":"user","content":"Say hello"}],"max_tokens":20}'
out="$(call_raw http://$SVC/v1/chat/completions "$body")"
check_eq "POST /v1/chat/completions answers 200" 200 "$(call_code http://$SVC/v1/chat/completions "$body")"
check "The reply names the model chat and has an assistant message" bash -c '[[ "$1" == *\"model\":\"chat\"* && "$1" == *\"role\":\"assistant\"* && "$1" == *\"content\":\"?*  ]]' _ "$out"
check_eq "A request for another model name is refused (404)" 404 "$(call_code http://$SVC/v1/chat/completions '{"model":"gpt-4","messages":[{"role":"user","content":"hi"}]}')"
check "The server exposes vLLM-style metrics (/metrics has vllm: series)" bash -c '[[ "$1" == *vllm:* ]]' _ "$(call_raw http://$SVC/metrics)"
