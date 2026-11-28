source "$KDRILL_HOME/courses/kubeflow-kserve/lib.sh"
I=iris; S=s3-credentials; SA=models-reader
b64d() { openssl base64 -d -A; }   # portable: macOS and Linux base64 differ on the decode flag
root_user="$(kubectl get secret minio-root -o jsonpath='{.data.MINIO_ROOT_USER}' | b64d)"
root_pass="$(kubectl get secret minio-root -o jsonpath='{.data.MINIO_ROOT_PASSWORD}' | b64d)"

check "A Secret exists with the store's credentials ($S)" kubectl get secret $S
why "kubectl apply -f manifests/storage.yaml after filling it in. The keys are in Secret minio-root."
kubectl get secret $S >/dev/null 2>&1 || exit 1
check_eq "The Secret's keys are the MinIO user and password" "$root_user:$root_pass" \
  "$(jp secret/$S '{.data.AWS_ACCESS_KEY_ID}' | b64d):$(jp secret/$S '{.data.AWS_SECRET_ACCESS_KEY}' | b64d)"
ep="$(jp secret/$S '{.metadata.annotations.serving\.kserve\.io/s3-endpoint}')"
check "The Secret names the in-cluster endpoint in the annotation serving.kserve.io/s3-endpoint (got: ${ep:-none})" bash -c '[[ "$1" == minio:9000 || "$1" == minio.*:9000 ]]' _ "$ep"
why "Without an endpoint the storage initializer talks to AWS S3. MinIO is Service minio, port 9000."
check_eq "The Secret says the endpoint is plain HTTP (serving.kserve.io/s3-usehttps: \"0\")" 0 "$(jp secret/$S '{.metadata.annotations.serving\.kserve\.io/s3-usehttps}')"
check "ServiceAccount $SA lists the Secret" bash -c '[[ " $1 " == *" '$S' "* ]]' _ "$(jp sa/$SA '{.secrets[*].name}')"
check_eq "The InferenceService runs as that ServiceAccount (spec.predictor.serviceAccountName)" $SA "$(jp $ISVC/$I '{.spec.predictor.serviceAccountName}')"
check_eq "The model still comes from the bucket (s3://models/iris/v2), not from a volume" s3://models/iris/v2 "$(jp $ISVC/$I '{.spec.predictor.model.storageUri}')"
check "No credentials are written into the InferenceService itself" bash -c '[[ "$1" != *AWS_* && "$1" != *kdrill-admin* ]]' _ "$(jp $ISVC/$I '{.spec}')"

fail_fast
if ! wait_isvc $I 60; then
  check "InferenceService $I is Ready ($(isvc_why $I))" false
  why "kubectl get pods; kubectl logs deploy/$I-predictor -c storage-initializer"
  exit 1
fi
check "InferenceService $I is Ready" isvc_ready $I
pod="$(pod_of $I)"
check_eq "The pod has an init container storage-initializer that finished successfully" 0 \
  "$(jp pod/${pod:-none} '{.status.initContainerStatuses[?(@.name=="storage-initializer")].state.terminated.exitCode}')"
check_eq "The model it downloaded is v2 (served from /mnt/models)" v2 "$(version_via $I-predictor $I "$SAMPLE")"
check_eq "The border sample is class 1 under v2" 1 "$(v1_preds $I-predictor $I "$BORDER")"
