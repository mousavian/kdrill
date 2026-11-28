# Models from an S3 store

## Concept

Models rarely sit on a volume you mount by hand. KServe's usual path is a **storage URI** to an object store (`s3://`,
`gs://`, `https://`, `hf://`, `oci://`, ...). When the URI is not a `pvc://`, the controller adds an **init container**
called `storage-initializer` to the predictor pod. It downloads the model into a shared `emptyDir` that is mounted at
`/mnt/models` in the serving container, then exits; the server starts afterwards and finds its files where it always
looks. Download time is therefore part of the pod's start-up, and a failed download shows up as a pod stuck in
`Init:Error` or `Init:CrashLoopBackOff`, with the reason in the **init container's** logs, not in the serving
container's.

Credentials follow the pod's **ServiceAccount**. The InferenceService names one in
`spec.predictor.serviceAccountName`; the storage initializer reads the Secrets listed in the account's `secrets:`.
For S3, the Secret carries the keys `AWS_ACCESS_KEY_ID` and `AWS_SECRET_ACCESS_KEY`, and **annotations** describe the
store: `serving.kserve.io/s3-endpoint` (host and port, needed for anything that is not AWS), `s3-usehttps` (`"0"` for
plain HTTP), `s3-region`, and a few more. The webhook copies the Secret's keys and annotations into the init container **when the pod is created**: a Secret you fix later reaches only new pods (`kubectl rollout restart deploy/<name>-predictor`). Without credentials the initializer fails with "Unable to locate
credentials"; without an endpoint it talks to AWS. The separation is the point: the service account (and the
Secret) belong to whoever owns the data, the InferenceService just says "run as this".

In this lab the store is MinIO, an S3-compatible server running in your namespace (Service `minio`, port 9000). Its root
user and password are in the Secret `minio-root`; a real setup would use a user that can only read the bucket.

## The situation

The bucket `models` holds `iris/v1` and `iris/v2`. The runtime `tiny` is installed. The InferenceService `iris` asks for
`s3://models/iris/v2` but has no credentials, so its pod fails in the storage initializer.
`manifests/storage.yaml` is a draft Secret and ServiceAccount.

## Your task

1. Look at the pod and at the logs of its `storage-initializer`.
2. Fill the Secret (user and password from `minio-root`, the two annotations for the in-cluster endpoint and plain
   HTTP), list it under the ServiceAccount `models-reader`, and make `iris` run as that account.
3. Watch the pod: the model is downloaded, `iris` becomes Ready and serves v2.

`kdrill verify` checks the Secret (keys equal MinIO's root credentials, endpoint `minio:9000` or
`minio.<ns>...:9000`, `s3-usehttps: "0"`), that the ServiceAccount lists it and `iris` uses the account, that the
`storageUri` is still `s3://models/iris/v2` and that no credentials are written into the InferenceService; then that
`iris` is Ready (up to 60 s), that the pod's `storage-initializer` init container exited 0, and that the answers come
from model v2.

## Useful commands

    kubectl get pods
    kubectl logs deploy/iris-predictor -c storage-initializer
    kubectl get isvc iris -o jsonpath='{.status.modelStatus.lastFailureInfo}'   # the failure is copied into the status
    kubectl get secret minio-root -o jsonpath='{.data.MINIO_ROOT_USER}' | base64 --decode; echo
    kubectl apply -f manifests/storage.yaml
    kubectl get pod -l serving.kserve.io/inferenceservice=iris -o jsonpath='{.items[0].spec.initContainers[*].name}{"\n"}'
    kubectl exec client -- curl -s -d '{"instances":[[6.3,2.9,5.0,1.7]]}' http://iris-predictor/v1/models/iris:predict

## On a real cluster

Use a store user with read access to one bucket, and let the Secret live in the namespace of the data science team.
On AWS you would use IAM roles for service accounts and drop the annotations. Besides ServiceAccount Secrets,
KServe supports a `storage` section on the model (`key`, `path`, `parameters`) that reads a shared `storage-config`
Secret, ClusterStorageContainers to teach it new URI schemes, and **modelcars** (`oci://` images that hold the model,
mounted without a copy). The same initializer image downloads from GCS, Azure, Hugging Face and HTTP.

## Read more

- https://kserve.github.io/website/latest/modelserving/storage/s3/s3/
- https://kserve.github.io/website/latest/modelserving/storage/storagecontainers/
- https://kserve.github.io/website/latest/modelserving/storage/oci/
