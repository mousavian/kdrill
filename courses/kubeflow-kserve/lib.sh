# Helpers for the kubeflow-kserve course. Lesson scripts source this file:
#   source "$KDRILL_HOME/courses/kubeflow-kserve/lib.sh"
# common.sh (check, jp, wait_until, ...) is already loaded at that point.
# Written for bash 3.2: no associative arrays, no mapfile.
#
# Every model server in this course is kdrill.local/tiny-model (base/images/tiny-model): a nearest-centroid
# classifier ("iris", four measurements, three classes) that speaks the KServe v1 and v2 protocols; the
# models are tiny JSON files (assets/models). Traffic is sent from the pod `client` (curl) in the lesson
# namespace, because the lab has no load balancer or ingress.

TM_VERSION="$(grep -m1 '^TINY_MODEL_VERSION=' "$KDRILL_HOME/base/images/tiny-model/build.sh" | cut -d= -f2)"
TINY_IMAGE="kdrill.local/tiny-model:$TM_VERSION"
CURL_IMAGE=docker.io/curlimages/curl:8.22.0
SI_IMAGE=docker.io/kserve/storage-initializer:v0.21.0@sha256:3a3a6a8053478c8d8d90f96fc5e54c1892c07784102dda70104374d4f89a3672
SIM_IMAGE=ghcr.io/llm-d/llm-d-inference-sim@sha256:9992453829c0dea8d120b8e0322bb0e4237cbb3c6d9ea3bdce060410c40c91c9   # v1.2.0
# MinIO, built from source by Chainguard (upstream stopped publishing images); arm64 + amd64, pinned by digest.
MINIO_IMAGE=docker.io/chainguard/minio@sha256:18c8fa28697b25e0f34c6faae171079e88a03efb8e76a21d3b5d07b4e3cbef3e
KS_DIR="$KDRILL_HOME/courses/kubeflow-kserve"
ISVC=inferenceservice.serving.kserve.io
SR=servingruntime.serving.kserve.io
CSR=clusterservingruntime.serving.kserve.io
IG=inferencegraph.serving.kserve.io
# Border sample: the v1 model says class 2 (virginica), the v2 model class 1 (versicolor).
BORDER='[[6.3,2.9,5.0,1.7]]'
SAMPLE='[[5.1,3.5,1.4,0.2],[6.0,2.9,4.5,1.5],[7.0,3.2,6.0,2.1]]'   # classes 0, 1, 2 under both models

# ------------------------------------------------------------ real nodes ----
guard_fake_nodes() {
  local n
  for n in $(kubectl get nodes -l type=kwok -o name 2>/dev/null) $(kubectl get nodes -l kwok.x-k8s.io/node=fake -o name 2>/dev/null); do
    kubectl taint "$n" kdrill.dev/fake=true:NoSchedule --overwrite >/dev/null 2>&1 || true
  done
  return 0
}
# ensure_images - the tiny-model image is imported (not pulled); the others are pulled once so lessons never wait on a registry
ensure_images() {
  local node="k3d-${KDRILL_CLUSTER:-kdrill}-server-0" img
  command -v docker >/dev/null 2>&1 || return 0
  if ! docker exec "$node" crictl inspecti "$TINY_IMAGE" >/dev/null 2>&1; then
    info "the image $TINY_IMAGE is missing from the node; importing it again..."
    "$KDRILL_HOME/base/images/tiny-model/build.sh" >/dev/null || die "could not import $TINY_IMAGE"
  fi
  for img in "$@"; do
    if ! docker exec "$node" crictl inspecti "$img" >/dev/null 2>&1; then
      info "pulling ${img%%@*}"
      docker exec "$node" crictl pull "$img" >/dev/null 2>&1 || info "(could not pre-pull $img; the kubelet will pull it)"
    fi
  done
  return 0
}

# ---------------------------------------------------------------- client ----
# client_up - the pod `client` (curl) in the lesson namespace; all requests of verify and the READMEs come from here
client_up() {
  if ! kubectl get pod client >/dev/null 2>&1; then
    kubectl apply -f - >/dev/null <<YAML
apiVersion: v1
kind: Pod
metadata:
  name: client
  labels: {app: client}
spec:
  terminationGracePeriodSeconds: 1
  containers:
  - name: curl
    image: $CURL_IMAGE
    command: [sh, -c, "trap 'exit 0' TERM; while true; do sleep 1; done"]
    resources:
      requests: {cpu: 5m, memory: 8Mi}
      limits: {memory: 64Mi}
YAML
  fi
  kubectl wait pod/client --for=condition=Ready --timeout=90s >/dev/null
}
# lesson_prep [EXTRA_IMAGE...] - first line of every lesson setup
lesson_prep() {
  guard_fake_nodes
  ensure_images "$CURL_IMAGE" "$@"
  ks_cleanup_all
  client_up
}

# call_raw URL [DATA] -> body (empty on connection errors); POST when DATA is given
call_raw() {
  local url="$1" data="${2:-}"
  if [[ -n "$data" ]]; then
    kubectl exec client -c curl -- curl -s --max-time 8 -H 'Content-Type: application/json' -d "$data" "$url" 2>/dev/null
  else
    kubectl exec client -c curl -- curl -s --max-time 8 "$url" 2>/dev/null
  fi
}
# call_code URL [DATA] -> HTTP status ("000" when unreachable)
call_code() {
  local url="$1" data="${2:-}"
  if [[ -n "$data" ]]; then
    kubectl exec client -c curl -- curl -s -o /dev/null -w '%{http_code}' --max-time 8 -H 'Content-Type: application/json' -d "$data" "$url" 2>/dev/null
  else
    kubectl exec client -c curl -- curl -s -o /dev/null -w '%{http_code}' --max-time 8 "$url" 2>/dev/null
  fi
}
# call_hdr URL HEADER [DATA] -> value of a response header (case-insensitive), empty if absent
call_hdr() {
  local url="$1" h="$2" data="${3:-}"
  if [[ -n "$data" ]]; then
    kubectl exec client -c curl -- curl -s -D - -o /dev/null --max-time 8 -H 'Content-Type: application/json' -d "$data" "$url" 2>/dev/null
  else
    kubectl exec client -c curl -- curl -s -D - -o /dev/null --max-time 8 "$url" 2>/dev/null
  fi | tr -d '\r' | awk -F': ' -v h="$(echo "$h" | tr 'A-Z' 'a-z')" 'tolower($1)==h {print $2}' | head -n 1
}
# v1 SVC MODEL INSTANCES -> body of POST http://SVC/v1/models/MODEL:predict
v1() { call_raw "http://$1/v1/models/$2:predict" "{\"instances\":$3}"; }
# v1_preds SVC MODEL INSTANCES -> "0 1 2" (the predictions, space separated)
v1_preds() { v1 "$@" | sed -n 's/.*"predictions": *\[\([^]]*\)\].*/\1/p' | tr -d ' ' | tr ',' ' '; }
# version_via SVC MODEL INSTANCES -> the X-Model-Version header of a v1 request
version_via() { call_hdr "http://$1/v1/models/$2:predict" X-Model-Version "{\"instances\":$3}"; }

# v2_infer SVC MODEL SHAPE FLAT -> body of POST http://SVC/v2/models/MODEL/infer, e.g. v2_infer iris-predictor iris '[1,4]' '[6.3,2.9,5.0,1.7]'
v2_infer() { call_raw "http://$1/v2/models/$2/infer" "{\"id\":\"kd\",\"inputs\":[{\"name\":\"input-0\",\"shape\":$3,\"datatype\":\"FP64\",\"data\":$4}]}"; }
# v2_preds SVC MODEL SHAPE FLAT -> the predictions of a v2 request, space separated
v2_preds() { v2_infer "$@" | sed -n 's/.*"data": *\[\([^]]*\)\].*/\1/p' | tr -d ' ' | tr ',' ' '; }

# count_versions N URL DATA -> "COUNT VERSION" lines, one per model_version seen in N v1 requests (run inside the client pod)
count_versions() {
  kubectl exec client -c curl -- sh -c "i=0; while [ \$i -lt $1 ]; do curl -s --max-time 5 -H 'Content-Type: application/json' -d '$3' $2; echo; i=\$((i+1)); done | grep -o '\"model_version\": *\"[^\"]*\"' | sed 's/.*: *\"//; s/\"//' | sort | uniq -c" 2>/dev/null
}

# --------------------------------------------------------- InferenceService ----
# isvc_cond NAME TYPE -> True/False/Unknown
isvc_cond() { jp "$ISVC/$1" "{.status.conditions[?(@.type==\"$2\")].status}"; }
isvc_ready() { [[ "$(isvc_cond "$1" Ready)" == True ]]; }
# wait_isvc NAME SECONDS -> poll until Ready
wait_isvc() {
  local end=$((SECONDS + $2))
  while (( SECONDS < end )); do isvc_ready "$1" && return 0; sleep 2; done
  return 1
}
# isvc_why NAME -> one line on why a service is not ready (status, model status, newest event)
isvc_why() {
  local m
  m="$(jp "$ISVC/$1" '{range .status.conditions[?(@.status!="True")]}{.type}={.status} {.reason} {.message}{"; "}{end}')"
  m="$(printf '%s' "$m" | sed 's/Stopped=False *; *//')"
  m="$m$(jp "$ISVC/$1" '{.status.modelStatus.lastFailureInfo.reason} {.status.modelStatus.lastFailureInfo.message}')"
  [[ -z "${m// /}" ]] && m="$(kubectl get events --field-selector "involvedObject.name=$1" -o jsonpath='{.items[-1].message}' 2>/dev/null)"
  echo "${m:-no status yet}"
}
# owned_by_isvc KIND/NAME ISVC -> success when the object is controlled by that InferenceService (not hand-made)
owned_by_isvc() {
  [[ "$(jp "$1" '{.metadata.ownerReferences[?(@.controller==true)].kind}/{.metadata.ownerReferences[?(@.controller==true)].name}')" == "InferenceService/$2" ]]
}
# pod_of ISVC [COMPONENT] -> name of a Running pod of the InferenceService component (default predictor)
pod_of() {
  kubectl get pods -l "serving.kserve.io/inferenceservice=$1,component=${2:-predictor}" --field-selector=status.phase=Running \
    -o jsonpath='{range .items[*]}{.metadata.name}{"\n"}{end}' 2>/dev/null | head -n 1
}
# container_arg ISVC COMPONENT -> the arguments of the first container of the component's Deployment
deploy_args() { jp "deploy/$1" '{.spec.template.spec.containers[?(@.name=="kserve-container")].args}'; }

# ------------------------------------------------------------- runtimes ----
# tiny_runtime NAME [KIND] [LABELS-AND-EXTRA] - print a working ServingRuntime for the tiny model server
#   env KS_RT_ENV: extra container env lines (YAML, 6 spaces), KS_RT_PROTO: protocol list, KS_RT_AUTOSELECT, KS_RT_PRIORITY
tiny_runtime_yaml() {
  local name="$1" kind="${2:-ServingRuntime}"
  cat <<YAML
apiVersion: serving.kserve.io/v1alpha1
kind: $kind
metadata:
  name: $name
spec:
  supportedModelFormats:
  - name: tinyml
    version: "1"
    autoSelect: ${KS_RT_AUTOSELECT:-true}${KS_RT_PRIORITY:+
    priority: $KS_RT_PRIORITY}
  protocolVersions: ${KS_RT_PROTO:-[v1, v2]}
${KS_RT_LABELS:+  labels:
$KS_RT_LABELS
}  containers:
  - name: kserve-container
    image: $TINY_IMAGE
    args: ["--model_name={{.Name}}", "--model_dir=/mnt/models", "--http_port=8080"]
${KS_RT_ENV:+    env:
$KS_RT_ENV
}    ports: [{containerPort: 8080, protocol: TCP}]
    resources:
      requests: {cpu: 50m, memory: 64Mi}
      limits: {cpu: 500m, memory: 192Mi}
YAML
}

# to_mi QUANTITY -> memory quantity in whole Mi ("512Mi" -> 512, "1Gi" -> 1024, "300M" -> 286, "" -> 0)
to_mi() {
  local q="$1"
  case "$q" in
    *Gi) echo $(( ${q%Gi} * 1024 )) ;;
    *Mi) echo "${q%Mi}" ;;
    *Ki) echo $(( ${q%Ki} / 1024 )) ;;
    *G) echo $(( ${q%G} * 953 )) ;;
    *M) echo $(( ${q%M} * 1000000 / 1048576 )) ;;
    "") echo 0 ;;
    *[!0-9]*) echo 0 ;;
    *) echo $(( q / 1048576 )) ;;
  esac
}
# traffic_during SECONDS URL DATA CMD... - hit URL from the client pod about 5 times a second while CMD runs (CMD is run
# in the foreground here, the request loop in the background in the pod); sets TD_N and TD_BAD (requests, non-200 answers)
traffic_during() {
  local secs="$1" url="$2" data="$3"; shift 3
  kubectl exec client -c curl -- rm -f /tmp/stop /tmp/loop.out >/dev/null 2>&1 || true
  kubectl exec client -c curl -- sh -c "end=\$((\$(date +%s)+$secs)); n=0; bad=0; while [ \$(date +%s) -lt \$end ] && [ ! -f /tmp/stop ]; do c=\$(curl -s -o /dev/null -w '%{http_code}' --max-time 3 -H 'Content-Type: application/json' -d '$data' $url); n=\$((n+1)); [ \"\$c\" = 200 ] || bad=\$((bad+1)); sleep 0.2; done; echo \$n \$bad > /tmp/loop.out" >/dev/null 2>&1 &
  local loop_pid=$!
  sleep 2
  "$@"
  local rc=$?
  kubectl exec client -c curl -- touch /tmp/stop >/dev/null 2>&1 || true
  wait "$loop_pid" 2>/dev/null
  local out; out="$(kubectl exec client -c curl -- cat /tmp/loop.out 2>/dev/null)"
  TD_N="$(echo "$out" | awk '{print $1}')"; TD_BAD="$(echo "$out" | awk '{print $2}')"
  : "${TD_N:=0}" "${TD_BAD:=999}"
  return $rc
}
# rollout_done DEPLOY -> success when the Deployment finished rolling out (all replicas updated, ready, no extras)
rollout_done() {
  local d="$1" s
  s="$(jp deploy/$d '{.spec.replicas} {.status.updatedReplicas} {.status.readyReplicas} {.status.replicas} {.metadata.generation} {.status.observedGeneration}')"
  set -- $s
  [[ "$1" == "$2" && "$1" == "$3" && "$1" == "$4" && "$5" == "$6" ]]
}

# ---------------------------------------------------------------- models ----
# models_up - PVC `models` (50 Mi) holding iris/v1/model.json and iris/v2/model.json
models_up() {
  kubectl create configmap kdrill-models --from-file=iris-v1.json="$KS_DIR/assets/models/iris-v1.json" \
    --from-file=iris-v2.json="$KS_DIR/assets/models/iris-v2.json" --dry-run=client -o yaml | kubectl apply -f - >/dev/null
  kubectl apply -f - >/dev/null <<YAML
apiVersion: v1
kind: PersistentVolumeClaim
metadata: {name: models}
spec:
  accessModes: [ReadWriteOnce]
  resources: {requests: {storage: 50Mi}}
---
apiVersion: v1
kind: Pod
metadata: {name: kdrill-seed}
spec:
  restartPolicy: Never
  terminationGracePeriodSeconds: 1
  securityContext: {runAsUser: 0}
  containers:
  - name: seed
    image: $TINY_IMAGE
    command: [sh, -c, "mkdir -p /m/iris/v1 /m/iris/v2 && cp /src/iris-v1.json /m/iris/v1/model.json && cp /src/iris-v2.json /m/iris/v2/model.json && chmod -R a+rX /m"]
    volumeMounts: [{name: m, mountPath: /m}, {name: src, mountPath: /src}]
  volumes:
  - {name: m, persistentVolumeClaim: {claimName: models}}
  - {name: src, configMap: {name: kdrill-models}}
YAML
  wait_until 90 bash -c "[[ \"\$(kubectl get pod kdrill-seed -o jsonpath='{.status.phase}')\" == Succeeded ]]" || die "the model PVC could not be filled"
  kubectl delete pod kdrill-seed --ignore-not-found --wait=false >/dev/null
}
# minio_up - MinIO (Deployment + Service `minio`, root credentials in Secret minio-root) with the bucket `models`
# holding iris/v1/model.json and iris/v2/model.json. Needs the lesson namespace.
minio_up() {
  kubectl create secret generic minio-root --from-literal=MINIO_ROOT_USER=kdrill-admin \
    --from-literal=MINIO_ROOT_PASSWORD=kdrill-admin-secret --dry-run=client -o yaml | kubectl apply -f - >/dev/null
  kubectl create configmap kdrill-models --from-file=iris-v1.json="$KS_DIR/assets/models/iris-v1.json" \
    --from-file=iris-v2.json="$KS_DIR/assets/models/iris-v2.json" --from-file=seed_s3.py="$KS_DIR/assets/seed_s3.py" \
    --dry-run=client -o yaml | kubectl apply -f - >/dev/null
  kubectl apply -f - >/dev/null <<YAML
apiVersion: apps/v1
kind: Deployment
metadata:
  name: minio
  labels: {app: minio}
spec:
  replicas: 1
  strategy: {type: Recreate}
  selector:
    matchLabels: {app: minio}
  template:
    metadata:
      labels: {app: minio}
    spec:
      terminationGracePeriodSeconds: 2
      containers:
      - name: minio
        image: $MINIO_IMAGE
        args: [server, /data, --address, ":9000", --console-address, ":9001"]
        envFrom: [{secretRef: {name: minio-root}}]
        env:
        - {name: MINIO_BROWSER, value: "off"}
        - {name: GOMAXPROCS, value: "1"}
        ports: [{name: s3, containerPort: 9000}]
        readinessProbe: {httpGet: {path: /minio/health/ready, port: 9000}, periodSeconds: 2}
        resources:
          requests: {cpu: 20m, memory: 64Mi}
          limits: {memory: 256Mi}
        volumeMounts: [{name: data, mountPath: /data}]
      volumes:
      - name: data
        emptyDir: {sizeLimit: 128Mi}
---
apiVersion: v1
kind: Service
metadata: {name: minio}
spec:
  selector: {app: minio}
  ports: [{name: s3, port: 9000, targetPort: s3}]
YAML
  kubectl rollout status deploy/minio --timeout=150s >/dev/null || die "MinIO did not start"
  kubectl delete pod kdrill-s3seed --ignore-not-found --wait=true >/dev/null 2>&1 || true
  kubectl apply -f - >/dev/null <<YAML
apiVersion: v1
kind: Pod
metadata: {name: kdrill-s3seed}
spec:
  restartPolicy: Never
  terminationGracePeriodSeconds: 1
  containers:
  - name: seed
    image: $SI_IMAGE
    command: [python, /models/seed_s3.py]
    envFrom: [{secretRef: {name: minio-root}}]
    volumeMounts: [{name: models, mountPath: /models}]
    resources: {requests: {cpu: 10m, memory: 64Mi}, limits: {memory: 256Mi}}
  volumes: [{name: models, configMap: {name: kdrill-models}}]
YAML
  wait_until 120 bash -c "[[ \"\$(kubectl get pod kdrill-s3seed -o jsonpath='{.status.phase}')\" == Succeeded ]]" \
    || { kubectl logs kdrill-s3seed 2>&1 | tail -3; die "the MinIO bucket could not be filled"; }
  kubectl delete pod kdrill-s3seed --ignore-not-found --wait=false >/dev/null
}

# ---------------------------------------------------------------- cleanup ----
# ClusterServingRuntimes are cluster-scoped and the course installs none of the stock ones (they use multi-gigabyte
# images), so every one in the cluster is a learner's or a lesson's.
ks_cleanup_all() {
  kubectl delete "$ISVC,$IG" --all -n "$KDRILL_NS" --ignore-not-found --timeout=90s >/dev/null 2>&1 || true
  kubectl delete "$SR" --all -n "$KDRILL_NS" --ignore-not-found --timeout=30s >/dev/null 2>&1 || true
  kubectl delete "$CSR" --all --ignore-not-found --timeout=30s >/dev/null 2>&1 || true
  return 0
}
# fail_fast - stop verify here when a check above already failed
fail_fast() { if (( _KD_FAIL > 0 )); then exit 1; fi; return 0; }
