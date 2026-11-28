# A transformer in front of the model

## Concept

Models want tensors; callers have documents, images, units and ids. The usual answer is a **pre/post-processing step** in
front of the model. KServe makes it a component of the InferenceService: `spec.transformer` is a second pod template next to
`spec.predictor`. In Standard mode it becomes a second Deployment, Service and HPA (`<name>-transformer`), and the
service's entry point moves: `status.address.url` now points at the transformer, which calls the predictor over the
cluster network and returns its reply to the client. Predictor and transformer scale, roll out and fail independently.

How the pieces meet:

- The transformer is a **custom container** (KServe's Python SDK has a `Model` class with `preprocess` and `postprocess`
  hooks; any HTTP program works). KServe starts it with the arguments `--model_name <service name>`,
  `--predictor_host <predictor service>.<namespace>` and `--http_port 8080`, which is how it finds the predictor.
- It talks the same protocol as the predictor, **v1** unless the service says otherwise
  (`PROTOCOL_VERSION` environment variable on the container, or `--protocol`), so the transformer calls
  `http://<predictor_host>/v1/models/<name>:predict`.
- Because it is a container, **what it starts is your business**: the draft uses the image that also holds the model server,
  whose default entry point is the server. Without a `command` the "transformer" pod would run a second model server (and fail:
  it has no model).

The transformer in this lab converts millimetres to centimetres on the way in (a `SCALE` of 10) and replaces class numbers by
class names on the way out. The predictor behind it is untouched, which is the point: the model team does not change.

## The situation

`iris` serves model v2 (centimetres in, class numbers out). The mobile app sends millimetres and wants names.
`manifests/isvc-transformer.yaml` is a draft `iris` with a transformer container.

## Your task

1. Apply the draft. The transformer pod does not run properly: find out why from its logs.
2. Fix it; call the service at its new address, from the client pod, with millimetres.

`kdrill verify` checks that the InferenceService has a transformer whose container runs `transformer.py`, that the predictor
still uses model v2, that both Deployments belong to the InferenceService, that it is Ready (up to 45 s) and that
`status.address.url` points at `iris-transformer`; that the sample flowers `[[51,35,14,2],[60,29,45,15],[70,32,60,21]]`
(millimetres) come back as `setosa versicolor virginica` through the transformer, while the predictor alone, sent the same
millimetres, gets the first one wrong; and that five requests through the transformer raise the predictor's own request
counter by five (the transformer really calls it).

## Useful commands

    kubectl apply -f manifests/isvc-transformer.yaml
    kubectl get isvc,deploy,svc,pods
    kubectl logs deploy/iris-transformer
    kubectl get isvc iris -o jsonpath='{.status.address.url}{"\n"}'
    kubectl exec client -- curl -s -d '{"instances":[[51,35,14,2]]}' http://iris-transformer/v1/models/iris:predict
    kubectl explain inferenceservice.spec.transformer

## On a real cluster

KServe's own `Model` base class in Python gives you the same arguments, health endpoints, v1/v2 and metrics, and the
image-transformer examples in the documentation do real pre-processing (resizing, normalising). A transformer is also where
feature lookups, tokenization or request logging go. Keep it light: every request makes an extra network hop, and it must scale
with the traffic, not with the model. The older `explainer` component follows the same pattern.

## Read more

- https://kserve.github.io/website/latest/modelserving/v1beta1/transformer/torchserve_image_transformer/
- https://kserve.github.io/website/latest/modelserving/v1beta1/custom/custom_model/
- https://kserve.github.io/website/latest/modelserving/data_plane/v1_protocol/
