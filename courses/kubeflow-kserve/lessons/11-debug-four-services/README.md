# Debug four broken services

## Concept

An InferenceService is a chain: the **API server** admits (or refuses) the object, the **KServe controller** resolves a
runtime and creates a Deployment, the **pod** runs an optional **storage-initializer** init container and then the
**model container**. A failure at each link leaves its evidence in a different place, so debugging is about asking the
right place:

1. *Does the object exist?* A validating webhook refuses nonsense (a replica range with min above max, a name that is not a
   DNS label) and `kubectl apply` prints the reason. Nothing is created, so there is nothing to describe.
2. *What does the status say?* `kubectl describe isvc NAME`, the `Ready`, `PredictorReady` and `IngressReady` conditions,
   `status.modelStatus` (its `lastFailureInfo` has a `reason` such as `NoSupportingRuntime` or `InvalidPredictorSpec`, and
   copies the storage initializer's error), and `kubectl get events` (InternalError warnings from the controller). A service
   that stays at `Ready: Unknown` with no pods is stuck before the Deployment: runtime resolution.
3. *What do the pods say?* `Init:Error` or `Init:CrashLoopBackOff` means the **storage initializer** failed (credentials,
   endpoint, bucket, path): `kubectl logs POD -c storage-initializer`. `CrashLoopBackOff` of the model container means the
   server did not start (missing files, bad arguments, out of memory: `kubectl describe pod` for `OOMKilled`):
   `kubectl logs POD -c kserve-container`, and `--previous` for the crash before.

A useful reflex is to follow the chain in order and stop at the first link that is wrong. The common causes are boring:
a path with a typo, a format no runtime serves, a bucket name, a replica range.

## The situation

Four InferenceServices came from a handover. The PVC `models` has `iris/v1` and `iris/v2`; MinIO has the same in the bucket `models`;
the runtime `tiny` (format `tinyml`) and the S3 credentials (Secret `s3-credentials`, ServiceAccount `models-reader`) are fine.
`ranker`, `scorer` and `tagger` exist and are not Ready; `viewer` is in `manifests/viewer.yaml` and is not applied. The
sources of the three applied ones are in `manifests/services.yaml`.

## Your task

1. Find what is wrong with each, the way described above, and fix it. Do not rewrite them as custom containers: they are
   models (`spec.predictor.model`, format `tinyml`) on the runtime `tiny`.
   `ranker` and `viewer` must serve model **v2**, `scorer` and `tagger` model **v1** (`tagger` from S3).
2. Record where the evidence of each fault was: `kubectl create configmap diagnosis --from-literal=ranker=... --from-literal=scorer=... --from-literal=tagger=... --from-literal=viewer=...`,
   each value one of `admission` (the API server refused it), `status` (the controller said it in the InferenceService status/events), `init-container` (the
   storage initializer's log), `container` (the model container's log).

`kdrill verify` checks the specs (formats, storage URIs, the service account of `tagger`, and that `viewer` exists with a sane
replica range), that all four are Ready (it waits up to 50 s in all), that each answers with the right model version, that
`tagger`'s storage initializer ran, and the four values of `diagnosis`.

## Useful commands

    kubectl get isvc,pods
    kubectl describe isvc scorer
    kubectl get isvc ranker -o jsonpath='{.status.modelStatus}{"\n"}'
    kubectl get events --sort-by=.lastTimestamp | tail
    kubectl logs deploy/ranker-predictor -c kserve-container
    kubectl logs deploy/tagger-predictor -c storage-initializer
    kubectl apply -f manifests/viewer.yaml

## On a real cluster

Add the controller's own log to the places to look (`kubectl -n kserve logs deploy/kserve-controller-manager`: it prints
the resolved container and every reconcile error), and `kubectl get isvc -A` as a first overview. Model storage problems
are the majority in practice: permissions, expired credentials, a path that exists in the registry but not in the bucket.
Image pull problems appear as `ErrImagePull` on the pod, and webhook problems as "failed calling webhook" when the
controller itself is down.

## Read more

- https://kserve.github.io/website/latest/modelserving/v1beta1/custom/custom_model/
- https://kserve.github.io/website/latest/admin/kubernetes_deployment/
- https://kubernetes.io/docs/tasks/debug/debug-application/debug-pods/
