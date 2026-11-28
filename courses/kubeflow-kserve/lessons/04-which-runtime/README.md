# Which runtime serves the model?

## Concept

There are two kinds of runtime: **ClusterServingRuntime** (cluster-wide, owned by the platform team) and
**ServingRuntime** (one namespace). When an InferenceService names only a `modelFormat`, the controller chooses:

1. the namespace's ServingRuntimes whose `supportedModelFormats` contain the format **with `autoSelect: true`**, the one
   with the highest `priority` first;
2. only then the ClusterServingRuntimes, by the same rule;
3. the first match wins. A namespaced runtime therefore beats a cluster runtime **whatever the priorities**.

The model can also say `spec.predictor.model.runtime: <name>`. Then that runtime is used (a ServingRuntime of the
namespace, or a ClusterServingRuntime), and it does not need `autoSelect` at all. `runtimeVersion`, the format's
`version` and the `protocolVersion` narrow the match further; a runtime that does not support the requested protocol
does not match (lesson 5).

The consequence is a classic trap: copy the platform's runtime into your namespace to change one setting, keep
`autoSelect: true`, and you have silently re-routed *every* new service of the namespace to your copy. Existing services
do not notice until their pods are recreated, so the damage shows up weeks later. A runtime meant for one service
should be opted out of auto-selection and named by that service.

Runtime fields flow into the pods: the container spec, `spec.labels` and `spec.annotations` (they land on the pod
template), volumes, node selectors. This lab's runtimes label their pods `kdrill.dev/runtime=<name>` and the tiny model
server reports the environment variable `SERVED_BY` in an `X-Served-By` header, so you can see who serves a request.

## The situation

The ClusterServingRuntime `tiny-shared` (`SERVED_BY=platform`) is installed and `iris-std` is served by it.
`manifests/runtime-debug.yaml` is a draft of a debug runtime in your namespace (it sets `SERVED_BY=debug`) and
`manifests/iris-debug.yaml` a draft service that should use it.

## Your task

1. Make `iris-debug` served by `tiny-debug` and nothing else.
2. Keep every other `tinyml` service of the namespace on `tiny-shared`. Do not edit the platform's runtime.

`kdrill verify` checks that `tiny-shared` is unchanged; that `tiny-debug` exists, sets `SERVED_BY=debug` and is not
auto-selected for `tinyml`; that `iris-debug` names it, is Ready (up to 40 s), answers with `X-Served-By: debug` and
has the pod label; that `iris-std` is Ready and still answers `platform`; and, **by creating a new tinyml service
`kd-probe`** (it removes it afterwards, about 10-20 s), that a service that names no runtime is served by the platform
runtime.

## Useful commands

    kubectl get clusterservingruntimes,servingruntimes
    kubectl get pods -L kdrill.dev/runtime
    kubectl get isvc iris-std -o jsonpath='{.spec.predictor.model}{"\n"}'
    kubectl exec client -- curl -si -d '{"instances":[[6.3,2.9,5.0,1.7]]}' http://iris-debug-predictor/v1/models/iris-debug:predict
    kubectl explain servingruntime.spec.supportedModelFormats

## On a real cluster

The platform team usually owns ClusterServingRuntimes (one per framework, version-pinned) and teams add namespaced ones
for special images. Check the effective choice with `kubectl get isvc <name> -o yaml` and the pods' labels or images;
the InferenceService does not record which runtime it resolved to. The `ServingRuntime` objects also
carry `disabled: true`, `multiModel` and `workerSpec` (multi-node) fields not covered here.

## Read more

- https://kserve.github.io/website/latest/modelserving/servingruntimes/
- https://kserve.github.io/website/latest/modelserving/v1beta1/custom/custom_model/
