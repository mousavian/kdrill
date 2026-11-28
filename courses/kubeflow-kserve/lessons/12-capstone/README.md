# Capstone - the flower service

## Concept

This lesson uses everything from the course on one service. The chain you debugged in lesson 11 is the order to follow:
admission, then the controller (runtime resolution, status, events), then the pod's init container (model storage), then the
model container, then the transformer. Fix one fault at a time: each fix lets the controller go one step further and reveals
the next fault. Before you touch anything, write down what the finished service must do (the acceptance list below);
`kdrill verify` runs that list.

Remember where each piece lives, because that decides where the fix goes. A **runtime** (here cluster-wide, owned by the
platform) holds the container, its probes and its resources, and applies to every service that selects it; a change rolls
the pods of all of them. The **storage Secret** is read when a pod is created, so a corrected Secret reaches only new pods.
The **InferenceService** holds the model, the service account, the transformer and the scaling fields of each component.
Predictor and transformer are separate Deployments: you restart, scale and debug them separately, and a request crosses
both. A service is "production quality" when it fails for the right reasons only: it is not routed to before the model
is loaded, it adds replicas with load, and an update changes nothing for its callers.

## The situation

The platform team wrote the bundle in `manifests/` for the product team's `flowers` service and it does not work:

- `platform.yaml`: the ClusterServingRuntime `tiny-prod` for the tiny model server (a model that takes 10 s to load).
- `storage.yaml`: the credentials for the model store: MinIO, Service `minio`, S3 API on port 9000, bucket `models`.
- `service.yaml`: the InferenceService `flowers`: a transformer (millimetres to centimetres, class names out) in front of the
  predictor, which loads `s3://models/iris/v2` through the storage initializer.

All three are applied. The InferenceService is not Ready, and there are **five faults**: one in each of the runtime, the
storage credentials, the transformer, the readiness probe and the scaling.

## Your task

Fix the objects (edit the files in `manifests/` and apply them again, or edit the live objects) until `flowers`:

1. is Ready and serves **model v2** fetched by the storage initializer from `s3://models/iris/v2`;
2. answers at `status.address.url` (the transformer): millimetres in, class names out;
3. runs as an ordinary KServe Standard-mode service: the predictor scales between **1 and 2 replicas on CPU, target 60
   percent** (HPA owned by the service);
4. survives a rollout of the predictor with **no failed request** (the model takes 10 s to load).

`kdrill verify` checks: the runtime container is `kserve-container`; the model still comes from `s3://models/iris/v2`; the
Secret's endpoint is `minio:9000`; the transformer starts `transformer.py`; the predictor's `minReplicas` (1 or unset),
`maxReplicas: 2`, `scaleTarget: 60`, `scaleMetric` cpu; an HTTP readiness probe on a model-ready path; both Deployments owned by
the InferenceService; Ready (up to 60 s); `status.address.url` on the transformer; the storage initializer exit code 0;
the three sample flowers `[[51,35,14,2],[60,29,45,15],[70,32,60,21]]` answered `setosa versicolor virginica` with the model
version `v2`; the HPA (max 2, target 60); and then **a rollout under traffic**: it patches an annotation on the predictor and sends
about five requests a second through the transformer (at least 50 requests, none may fail, rollout done within 90 s).
A passing verify takes about a minute.

## Useful commands

    kubectl get isvc,pods,hpa
    kubectl describe isvc flowers
    kubectl get isvc flowers -o jsonpath='{.status.modelStatus}{"\n"}'
    kubectl logs deploy/flowers-predictor -c storage-initializer
    kubectl logs deploy/flowers-transformer
    kubectl get clusterservingruntimes tiny-prod -o yaml
    kubectl exec client -- curl -s -d '{"instances":[[51,35,14,2]]}' http://flowers-transformer/v1/models/flowers:predict

## On a real cluster

The same checklist applies with real models: a long `startupProbe`, memory from measured peaks, credentials from a managed
identity, a metric closer to the model than CPU, and a gateway or Gateway API route in front of the transformer, with a canary
by weighted routes or an InferenceGraph. KServe also offers request/response logging (`logger`), request batching
(`batcher`), explainers and, for large language models, the LLMInferenceService.

## Read more

- https://kserve.github.io/website/latest/get_started/
- https://kserve.github.io/website/latest/modelserving/storage/s3/s3/
- https://kserve.github.io/website/latest/modelserving/inference_graph/
