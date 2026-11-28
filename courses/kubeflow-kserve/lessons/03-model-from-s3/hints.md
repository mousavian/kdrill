See why the pod fails, from the init container that downloads the model:

    kubectl get pods
    kubectl logs deploy/iris-predictor -c storage-initializer

KServe gives the storage initializer the credentials of the pod's **ServiceAccount**: it looks at the Secrets the
account lists in `secrets:`. The Secret describes the store with annotations, for example
`serving.kserve.io/s3-endpoint: <host:port>` and `serving.kserve.io/s3-usehttps: "0"`.
---
1. Fill `manifests/storage.yaml`: copy `MINIO_ROOT_USER` / `MINIO_ROOT_PASSWORD` from Secret `minio-root` into the keys
   `AWS_ACCESS_KEY_ID` / `AWS_SECRET_ACCESS_KEY` (`kubectl get secret minio-root -o jsonpath='{.data.MINIO_ROOT_USER}' | base64 --decode`),
   add the two annotations (endpoint `minio:9000`, HTTPS off) and put the Secret under `secrets:` of ServiceAccount
   `models-reader`.
2. Set `spec.predictor.serviceAccountName: models-reader` on the InferenceService and apply it again.
---
See solution/ (the credentials are read from minio-root by the commands, not typed):

    kubectl apply -f solution/storage.yaml
    kubectl apply -f solution/isvc.yaml
