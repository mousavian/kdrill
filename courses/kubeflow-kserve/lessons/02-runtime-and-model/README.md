# Runtime and model are two objects

## Concept

An InferenceService can describe its predictor as a **model**: `spec.predictor.model` says which *format* the model has
(`modelFormat.name`, for example `sklearn` or `tinyml`) and where it is stored (`storageUri`). It does not say how to run
it. That is the job of a **ServingRuntime** (namespaced) or **ClusterServingRuntime** (cluster-wide): a pod template
with the server image, its arguments, resources and the list of model formats it can serve
(`supportedModelFormats`). The controller finds the runtime whose `supportedModelFormats` contain the model's format,
fills the template into the predictor pod, and substitutes `{{.Name}}` with the InferenceService name.
The platform team owns the runtime; the people with a model write only the InferenceService.

Three rules from this lesson's draft. A runtime is picked automatically only for formats marked **`autoSelect: true`**
(otherwise a service must name it with `spec.predictor.model.runtime`). The runtime's main container **must be called
`kserve-container`**. And the arguments are the runtime's business: the tiny server wants `--model_name`, and
`--model_dir=/mnt/models`, the directory where KServe puts the model.

Where the model comes from is the `storageUri`. `pvc://<claim>/<path>` mounts a PersistentVolumeClaim into the pod at
`/mnt/models` (the path inside the claim becomes the directory); no copy is made, so it needs no storage initializer.
The tiny server finds `model.json` under `/mnt/models` and serves it.

The stock KServe runtimes (sklearn, xgboost, huggingface, ...) use multi-gigabyte images and are not installed in this
lab; every lesson writes its own runtime around `kdrill.local/tiny-model`.

## The situation

The PVC `models` holds two models, `iris/v1` and the retrained `iris/v2`. The InferenceService `iris` asks for
`iris/v1` as format `tinyml` and is not Ready: no runtime serves that format. `manifests/runtime.yaml` is a draft
ServingRuntime `tiny` with three mistakes.

## Your task

1. Apply the draft runtime. Read how the InferenceService reports the problem (`kubectl describe isvc iris`, its
   `status.modelStatus`, the events) and fix the runtime until `iris` serves `iris/v1`.
2. The data scientists published `iris/v2`. Point the InferenceService at it by changing **only** the InferenceService.

`kdrill verify` checks that the ServingRuntime `tiny` exists with a container `kserve-container`, `autoSelect: true`
for `tinyml` and `--model_name={{.Name}}`; that `iris` has no custom `containers` and its `storageUri` is
`pvc://models/iris/v2`; that it is Ready (up to 40 s); that the pod runs the runtime's arguments (no `--builtin`) and
has `/mnt/models/model.json`; and that it answers as model **v2**, which classifies the border sample `[6.3,2.9,5.0,1.7]`
as class 1 (v1 says class 2).

## Useful commands

    kubectl apply -f manifests/runtime.yaml
    kubectl get servingruntimes,isvc,pods
    kubectl describe isvc iris
    kubectl get isvc iris -o jsonpath='{.status.modelStatus}{"\n"}'
    kubectl exec deploy/iris-predictor -c kserve-container -- ls -R /mnt/models
    kubectl exec client -- curl -s -d '{"instances":[[6.3,2.9,5.0,1.7]]}' http://iris-predictor/v1/models/iris:predict

## On a real cluster

KServe ships runtimes for the common frameworks as ClusterServingRuntimes and picks one from `modelFormat` (and
`runtimeVersion`); `kubectl get clusterservingruntimes` lists them. Models usually live in object storage rather
than on a PVC (next lesson). A runtime you do not want to be picked automatically can still be named explicitly.

## Read more

- https://kserve.github.io/website/latest/modelserving/servingruntimes/
- https://kserve.github.io/website/latest/modelserving/storage/pvc/pvc/
- https://kserve.github.io/website/latest/modelserving/v1beta1/custom/custom_model/
