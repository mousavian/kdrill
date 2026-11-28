# The v1 and v2 inference protocols

## Concept

KServe defines how a client talks to a model, so that any client can call any runtime.

- **v1** (the original, per model): `GET /v1/models/<name>` tells whether the model is ready, and
  `POST /v1/models/<name>:predict` takes `{"instances": [...]}` and answers `{"predictions": [...]}`. Simple, no metadata.
- **v2**, the *open inference protocol* shared with Triton and other servers: `GET /v2/health/live` and
  `/v2/health/ready` for the server, `GET /v2/models/<name>/ready` for one model, `GET /v2/models/<name>` for its
  **metadata** (name, versions, platform, and the names, datatypes and shapes of inputs and outputs), and
  `POST /v2/models/<name>/infer` with typed tensors: `{"inputs":[{"name","shape","datatype","data"}]}` answered with
  `{"outputs": [...]}`. v2 also has a gRPC flavour and is the base of the LLM protocols.

Two settings decide which one an InferenceService uses. The runtime lists the protocols it can speak in
**`protocolVersions`**. The service may ask for one with **`spec.predictor.model.protocolVersion`**; the runtime
selection of lesson 4 skips runtimes that do not list it. With nothing requested, v1 is assumed for the Service's
metadata and for the transformer (lesson 10); a runtime that serves both leaves both endpoints open. `protocolVersions`
is a promise by whoever wrote the runtime: KServe does not check that the server really speaks it.

The model-ready endpoints matter operationally: a server is *live* as soon as its process runs and *ready* only
once the model is loaded. Lesson 7 wires readiness probes to them.

The tiny server implements both protocols with the same model, so you can compare the two shapes of a request.

## The situation

`iris` (model `iris/v2` from the PVC) asks for `protocolVersion: v2`. The runtime `tiny` lists only `v1`, so no runtime
matches and the service is not Ready. The client team's code sends v2 requests.

## Your task

1. Find out why `iris` is not Ready (`kubectl get isvc iris -o jsonpath='{.status.modelStatus}'`) and fix the runtime
   without dropping v1 (other teams still use it). `manifests/runtime.yaml` is what is applied now.
2. From the `client` pod, call the v2 health and model-ready endpoints, the model **metadata**, and an infer request.
3. Write the model's contract into a ConfigMap `contract` with the keys `input` (name of the input tensor), `output`
   (name of the output tensor), `features` (values per instance), `version` and `platform`, as the metadata reports them.

`kdrill verify` checks that the service asks for v2 and the runtime lists v1 and v2; that `iris` is Ready (up to 45 s);
the v2 endpoints (`/v2/health/ready`, `/v2/models/iris/ready` answer 200), a v2 infer of the border sample
`[6.3,2.9,5.0,1.7]` (class 1 under v2) with the model version in the reply, and v1 predict on the same service; and
that the ConfigMap's five values equal the live metadata.

## Useful commands

    kubectl get isvc iris -o jsonpath='{.status.modelStatus}{"\n"}'
    kubectl exec client -- curl -s -i http://iris-predictor/v2/health/ready
    kubectl exec client -- curl -s http://iris-predictor/v2/models/iris
    kubectl exec client -- curl -s -d '{"inputs":[{"name":"input-0","shape":[1,4],"datatype":"FP64","data":[6.3,2.9,5.0,1.7]}]}' http://iris-predictor/v2/models/iris/infer
    kubectl create configmap contract --from-literal=input=... --dry-run=client -o yaml

## On a real cluster

The stock runtimes (scikit-learn, XGBoost, Triton, vLLM, ...) declare their protocols the same way. Use v2 when you
need tensor metadata, binary data or gRPC (`kserve-grpc` port names), and v1 for quick JSON. Large language models add an
OpenAI-compatible layer (`/openai/v1/chat/completions`, next lesson) next to v2. An ingress adds the model name or
the host in front; inside the cluster the Service `<name>-predictor` is enough.

## Read more

- https://kserve.github.io/website/latest/modelserving/data_plane/v1_protocol/
- https://kserve.github.io/website/latest/modelserving/data_plane/v2_protocol/
- https://kserve.github.io/website/latest/modelserving/data_plane/data_plane/
