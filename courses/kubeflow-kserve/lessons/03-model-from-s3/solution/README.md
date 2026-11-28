The storage initializer is an init container KServe adds to the pod when the `storageUri` is not a `pvc://`. It reads
credentials from the Secrets of the pod's ServiceAccount, and the Secret's annotations tell it which S3 endpoint to use:

    kubectl apply -f solution/storage.yaml
    kubectl apply -f solution/isvc.yaml
    kubectl wait isvc/iris --for=condition=Ready --timeout=90s
    kubectl logs deploy/iris-predictor -c storage-initializer
