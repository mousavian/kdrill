# An OpenAI-compatible runtime

## Concept

Language-model servers (vLLM, Hugging Face's text-generation server, llama.cpp, ...) speak the **OpenAI API**:
`POST /v1/chat/completions` and `/v1/completions` with a `model` name in the body, `GET /v1/models`, streaming over
server-sent events. KServe serves them with the same two objects as any model: a ServingRuntime that wraps the server
image, and an InferenceService whose `modelFormat` selects it. KServe's own Hugging Face runtime does exactly that, and
the newer **LLMInferenceService** resource (part of the same release, built on Gateway API and an inference scheduler;
not installed in this small lab) adds LLM-specific scaling and routing.

What changes compared with the tiny classifier is only what you must get right in the runtime:

- **The port.** KServe routes the `<name>-predictor` Service (port 80) to container port **8080** and probes it, unless the
  runtime declares `ports`. vLLM listens on 8000: declare it, or start the server on 8080.
- **The model name.** An OpenAI client passes `"model": "<name>"` and the server rejects names it does not serve.
  Pass the InferenceService name with `--model={{.Name}}`, so one runtime serves many services under their own names.
- **Resources and start-up time**: real models need memory (and GPUs, via `resources.limits` and node selectors) and take
  minutes to load; lesson 7 covers probes for that.

The model server in this lab is llm-d's **inference simulator**: it has no weights, answers with canned sentences after a
configurable delay, but it implements the OpenAI endpoints and exports vLLM's metric names, which is enough to learn
how such a runtime is wired. It is 45 MB and needs no GPU.

## The situation

`manifests/runtime.yaml` is a draft runtime for the simulator and `chat` is an InferenceService with `modelFormat:
openai-chat`. The pod runs but `chat` is not Ready.

## Your task

1. Find out why the pod is not Ready and fix the runtime.
2. Make the service answer to its own name: the OpenAI `model` must be `chat`.

`kdrill verify` checks that the runtime's arguments use `{{.Name}}`; that `chat` has no custom containers and is Ready
(up to 45 s); that `GET /v1/models` lists `chat`; that `POST /v1/chat/completions` with `"model":"chat"` answers 200
with an assistant message from model `chat`; that another model name is refused (404); and that `/metrics` has
`vllm:` series.

## Useful commands

    kubectl get isvc,pods
    kubectl describe pod -l serving.kserve.io/inferenceservice=chat | grep -i -A2 readiness
    kubectl logs deploy/chat-predictor -c kserve-container
    kubectl exec client -- curl -s http://chat-predictor/v1/models
    kubectl exec client -- curl -s http://chat-predictor/v1/chat/completions -H 'Content-Type: application/json' -d '{"model":"chat","messages":[{"role":"user","content":"hi"}]}'

## On a real cluster

Real LLM runtimes use `nvidia.com/gpu` limits, `/dev/shm` volumes, long `startupProbe`s and large memory limits, and
KServe's Hugging Face runtime downloads the model with the storage initializer (`hf://` URIs). The `agent` sidecar you see
in the pod is KServe's: it handles model-pull and request logging/batching when those are configured. For high
traffic, see the LLMInferenceService docs: it adds prefill/decode separation, a scheduler that routes by KV cache, and
autoscaling on LLM metrics.

## Read more

- https://kserve.github.io/website/latest/modelserving/v1beta1/llm/huggingface/
- https://kserve.github.io/website/latest/modelserving/servingruntimes/
- https://llm-d.ai/
