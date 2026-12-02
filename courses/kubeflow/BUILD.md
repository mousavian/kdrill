# BUILD brief — Kubeflow courses

**Queue check first:** open `courses/QUEUE.md`. Build the first course listed
there that still has a `BUILD.md`. If that is not this one, stop reading this
file and open that course's brief instead.

**Progress:** Course 1 (`kubeflow-trainer`, 11 lessons, Trainer v2.4.0), Course 2 (`kubeflow-kserve`, 12 lessons, KServe
v0.21.0 in Standard mode) and Course 3 (`kubeflow-katib`, 14 lessons, Katib v0.19.0) are **built** (see STATUS.md and
"Notes from building Course 1" / "Course 2" / "Course 3" at the end of this file). Continue with Course 4
(`kubeflow-pipelines`); do not rebuild Courses 1 to 3. Keep this file until the last Kubeflow course is built.

You are building kdrill course material in a fresh session. Read, in this
order, before writing anything:

1. `hack/COURSE_AUTHORING.md` — layout, limits, quality bar, test cycle, and the
   section "Building from a BUILD.md brief" (your permissions and hand-off).
2. `DESIGN.md`, `README.md`, `STATUS.md`, `base/lib/common.sh`, `base/images/README.md`.
3. `courses/training-platform/` (or `courses/training/` before the rename), `courses/inference/`, `courses/llm-from-zero/` and `courses/fine-tuning/` if built —
   Kubeflow wraps the mechanics those courses teach by hand. Reuse the `ml-tiny`
   image, its training script and the model servers; do not fork them.
4. `courses/kyverno/` for a helm/manifest-installed component with webhooks
   and clean uninstall.

## Goal

A learner who finishes knows what each Kubeflow project is for, can use the
main ones through their CRDs, and understands what they add over plain
Jobs/Deployments. Kubeflow is a set of separate projects; the full platform
(dashboard, profiles, notebooks, Istio, Dex) does not fit on this machine and
is not installed.

## The key decision: several small courses, not one

The engine installs all of a course's components on `course start`, and
Kubeflow's projects together need far more than the ~1.5 GB budget. So this
brief produces **one course per project**, each with its own components, built
and committed **one after another** (this is the one exception to "one course
per session"; you may also stop after any of them and leave the rest):

| Order | Course dir | Project | Fit on this machine |
|---|---|---|---|
| 1 | `courses/kubeflow-trainer` | Kubeflow Trainer (v2: `TrainJob`, runtimes) | **BUILT** (fits: controller about 60 MB) |
| 2 | `courses/kubeflow-kserve` | KServe (`InferenceService`) in its no-Knative deployment mode | **BUILT** (fits: controller about 30 MB, no cert-manager) |
| 3 | `courses/kubeflow-katib` | Katib (`Experiment`, `Suggestion`, `Trial`) | **BUILT** (fits: controller + DB manager + PostgreSQL about 55 MB) |
| 4 | `courses/kubeflow-pipelines` | Kubeflow Pipelines | probably too heavy (API server, DB, object store, workflow controller); measure before committing to it |

After the last one, replace this directory with either nothing (delete
`courses/kubeflow`) or a short `README.md` that maps the Kubeflow projects to
the kdrill courses. Record in STATUS.md which projects were built, which were
skipped and why, and what was not attempted (Notebooks, Model Registry,
Spark Operator, central dashboard / profiles / multi-tenancy).

For anything that does not fit: first try the leanest install (single replicas,
smallest DB, optional controllers off, requests cut down). If it still does not
fit, a read-only lesson set is **not** an acceptable substitute — skip
the course and say so. Every kdrill lesson must be hands-on and verifiable.

No lesson cap in any of them.

## Machine constraints

8 GB Mac, Docker VM 4 GB, one k3s node (v1.35.x), CPU only, arm64. Every image
must have an arm64 variant — several Kubeflow images historically did not;
check each one before designing lessons around it. Training runs use the
`ml-tiny` image and finish in 1–3 minutes. Memory does not come back after
`course stop` until the cluster restarts; restart the dev cluster between courses
when measuring.

## Course 1 — `kubeflow-trainer`

Components: `jobset` (reuse if `training` created it), `kubeflow-trainer`
(controller + CRDs, pinned release manifests), `ml-tiny-image`, `kueue` (reuse).
Do **not** install the stock runtimes that reference large upstream images;
lessons define their own runtimes around `ml-tiny`.

Outline (starting point):
1. From Job to `TrainJob`: run the tiny training through a `ClusterTrainingRuntime`;
   see the JobSet and Jobs it creates. Starts with a TrainJob pointing at a
   runtime that does not exist.
2. Runtimes vs jobs: platform team owns the runtime (image, launcher, policy),
   user owns the TrainJob (args, resources, node count). Write a namespaced
   `TrainingRuntime`.
3. Overriding the trainer: image, command/args, env, resources per node.
4. Distributed PyTorch: `numNodes: 2`, how rank/world size/master address reach
   the pods (which env vars the pinned version injects — verify), DDP on CPU.
5. Datasets and models as initializers (if the pinned version supports
   initializer steps without large images; otherwise a PVC-based equivalent
   through `podTemplateOverrides` or the version's equivalent field).
6. Checkpoints and resume with a PVC under a TrainJob; what restarts mean for a JobSet.
7. Failure and suspension: `suspend`, failure conditions, cleaning up.
8. Kueue + TrainJob: queue label, admission, quota (check that the pinned Kueue
   supports TrainJob; enable the integration in the kueue component if needed
   without breaking the gpu-scheduling course).
9. Scheduling policy on fake GPU nodes (`kind: sim`): a multi-node TrainJob
   requesting `nvidia.com/gpu`, gang behaviour, what Pending looks like.
10. Legacy `PyTorchJob` (Training Operator v1) — reading-level comparison inside
    a lesson README only, plus migrating one v1 manifest to a TrainJob as the task.
11. Capstone: a runtime + queued, resumable 2-node TrainJob with a planted fault.

## Course 2 — `kubeflow-kserve`

Components: KServe controller + CRDs in the deployment mode that needs no
Knative (called RawDeployment / "Standard" depending on version — verify), its
certificate dependency (cert-manager, or self-signed certs if supported), and
ingress disabled or pointed at the Gateway API only if the envoy component is
reused. Model storage: a PVC or a tiny in-cluster HTTP/MinIO store populated in
setup — no cloud buckets, no large downloads.

Outline (starting point):
1. First `InferenceService` with a custom predictor container (the tiny model
   server); see the Deployment/Service KServe creates; call it.
2. Storage initializer: `storageUri` from a PVC (and S3-style from MinIO with
   a service account secret); the model arrives in `/mnt/models`.
3. `ServingRuntime` / `ClusterServingRuntime`: separate "how to serve" from
   "which model"; write one for the tiny server. For an LLM lesson, a runtime
   around the llama.cpp server if the `inference` course's model component exists.
4. The inference protocol (v1/v2 or OpenAI-compatible, as the pinned version
   offers) — readiness, model metadata, predict.
5. Probes, resources and model-load time under KServe.
6. Autoscaling in this mode (HPA, or KEDA if the version supports it), min/max replicas.
7. Canary rollout: `canaryTrafficPercent` — verify whether it works without
   Knative on the pinned version; if not, teach the supported rollout path and say why.
8. Transformer + predictor (pre/post-processing container in front of the model).
9. Multi-model: `InferenceGraph` or ModelMesh-style serving only if it fits and
   has arm64 images; otherwise leave out.
10. Debugging a failed InferenceService: conditions, storage-initializer logs,
    webhook rejections; planted faults.
11. Capstone.

## Course 3 — `kubeflow-katib` (only if it fits)

Components: Katib controller, DB manager and the smallest database it
supports, metrics collection via stdout/file collector (no extra services).
Suggestion pods are created per experiment — measure them.

Outline: 1. First `Experiment` (random search over learning rate for the tiny
GPT, objective = final loss printed by the script) → 2. Trial templates and
parameter substitution → 3. Metrics collectors (stdout format vs file) → 4.
Search algorithms (grid, random, Bayesian) on a tiny budget → 5. Parallelism,
max trials, failed-trial limits, resource use → 6. Early stopping (median stop)
→ 7. Reading results and re-running the best trial → 8. Katib with a TrainJob or
plain Job as the trial worker → 9. Kueue quota around trials → 10. Capstone.
Compare, in a README, with the Indexed-Job sweep from the `training` course.

## Course 4 — `kubeflow-pipelines` (only if it fits)

Try the standalone install trimmed to one replica each, smallest DB and object
store. Pipelines are compiled with the `kfp` SDK: lessons ship **pre-compiled
pipeline YAML** so the learner needs no Python on the host, and may add an
optional step that compiles inside a pod. Outline: components and a two-step
pipeline → parameters and artifacts → caching → conditionals and loops →
resource requests per step → a prep → train → eval → gate pipeline reusing the
fine-tuning course's steps → recurring runs → debugging a failed step.
If it does not fit, skip it and record the measured numbers.

## How verify should work (all courses)

- Assert on CR status conditions, the child objects created, pod exit codes,
  files/metrics produced by the run, and real requests for serving lessons.
- Guard against cheats: creating the child Job/Deployment by hand instead of
  the CR, pointing at a pre-made result, shrinking the experiment to one trial.
- Runs take minutes: README states the wait; verify polls with a clear message.

## Known traps

- Webhooks with no backend block namespace cleanup and `course stop`; uninstall
  order matters (CRs → controllers → webhooks → CRDs). Test stop/start twice.
- Several projects ship cert-manager or their own cert jobs; never leave two
  copies installed by different courses.
- CRD-heavy installs grow k3s memory permanently until restart.
- Version skew: Trainer needs a specific JobSet; Kueue integrations are
  version-gated; KServe pins Gateway API/cert-manager ranges.
- Real pods must never land on KWOK fake nodes, and sim lessons must tolerate
  the control-plane taint handling described in `hack/COURSE_AUTHORING.md`.

## Check upstream before relying on it

For every project: current stable release, supported Kubernetes versions
(cluster is v1.35.x), arm64 images, install manifests/helm chart and how to
disable optional parts, exact CRD field names (`kubectl explain` on the live
cluster — the Trainer v2 API in particular changed during its alpha).

## Done means

For each course built: every lesson passes the full test cycle in
`hack/COURSE_AUTHORING.md`; stop/start is clean; footprint measured and written
in STATUS.md; committed to `main` before starting the next. At the end this
file is deleted (or replaced by the overview README described above).

## Notes from building Course 1 (`kubeflow-trainer`)

Facts a later Kubeflow course can reuse (details in STATUS.md, decisions 53 onwards):

- **Component pattern for a CRD-heavy project without a helm repo:** `base/components/kubeflow-trainer` vendors the small
  non-CRD part of the upstream kustomize output (`controller.yaml`, image pinned by index digest) and downloads the
  four huge CRDs (2.5 MB) from the pinned tag at install time into `$KDRILL_STATE_DIR/cache/`, checking sha256
  (`crds.sha256`). Rendering used `kubectl kustomize` on a local clone of the tag, minus the bundled JobSet.
- Trainer v2.4.0 needs only a JobSet controller (built against **JobSet v0.13.0**, the version the repo's `jobset`
  component installs) and **no cert-manager**: the controller generates its own webhook certificate
  (`certManagement.enable: true`). Kubernetes >= 1.31.
- Webhooks are `failurePolicy: Fail`, scoped to `trainer.kubeflow.org` resources only. Kueue (v0.20.4, TrainJob
  integration on by default) also registers TrainJob webhooks, and it starts the TrainJob controller by itself
  when the CRD appears later: no Kueue restart or config change is needed whichever is installed first.
- The upstream stock runtimes pull multi-GB images and are not installed; lessons write their own runtimes.
- Engine stops components in `course.yaml` order, so `teardown.sh` removes TrainJobs/runtimes first.
- v2.4.0 ships an experimental `OptimizationJob` CRD (`trainer.kubeflow.org`: random-search hyperparameter
  optimization over TrainJob trials, behind the controller feature gates `OptimizationJob` and `TrainJobStatus`, which the
  `kubeflow-trainer` component does not enable). The CRD is installed, the feature is not taught; look at it again
  when designing the Katib course (docs: `docs/user-guides/optimizationjob.md` in the Trainer repository).

## Notes from building Course 2 (`kubeflow-kserve`)

Facts a later Kubeflow course can reuse (details in STATUS.md, decisions 65 onwards):

- KServe v0.21.0 (latest stable on 2026-11-28; v0.22.0-rc0 exists). "Standard" is the current name of RawDeployment
  (`defaultDeploymentMode: Standard`, annotation `serving.kserve.io/deploymentMode: Standard`). The release asset `kserve.yaml`
  bundles everything; the `base/components/kserve` component vendors only the isvc controller part
  (`controller.yaml`, 19 KB, images pinned by index digest) and downloads the six `serving.kserve.io` CRDs
  (`kserve-crds.yaml`, 2.3 MB, sha256 in `crds.sha256`) from the release at install time.
- **cert-manager is not needed if you bring your own certificate.** The controller mounts the Secret
  `kserve-webhook-server-cert` and the webhook configurations need a `caBundle`; the upstream manifests get both from
  cert-manager. `install.sh` makes a self-signed CA certificate with `openssl`, stores it in that Secret and sed-substitutes it
  into `controller.yaml` (placeholder `KDRILL_CA_BUNDLE`). The CRDs of the release asset have no conversion webhook.
- The CRDs ship **without descriptions**: `kubectl explain` shows field names only.
- Standard mode facts verified on the live cluster: `canaryTrafficPercent` is accepted and ignored (the rolling update
  replaces everything, no PREV/LATEST); `minReplicas: 0` is accepted and the HPA keeps one pod; an InferenceService with no
  scaling fields gets an HPA with min = max = 1; `status.address.url` points at the transformer when there is one; the
  default readiness probe is a TCP check on the container port; the chosen runtime is not recorded anywhere (a runtime's
  `spec.labels` do reach the pods); namespaced runtimes are tried before cluster runtimes whatever the priority and only
  `autoSelect: true` formats are candidates; a runtime change rolls the pods; S3 annotations of a Secret are copied into the
  pod when it is created; a failed storage initializer is copied into `status.modelStatus.lastFailureInfo`.
- `InferenceGraph` (Splitter, Sequence, Ensemble, Switch) works in Standard mode with the multi-arch `kserve/router` image and is
  the supported way to split traffic; its router calls `http://<service>-predictor.<ns>.svc.cluster.local/v1/models/<service>:predict`.
- The tiny model server and transformer live in `base/images/tiny-model` (stdlib Python on python:3.13-alpine, 70 MB). Models are
  JSON files; `assets/models/` of the course holds v1 and v2 (the border sample `[6.3,2.9,5.0,1.7]` is class 2 under v1,
  class 1 under v2). MinIO for S3 lessons: Chainguard build, pinned by digest, filled by a pod that runs boto3 from the
  KServe storage-initializer image.
- Not taught: LLMInferenceService (needs Gateway API, LeaderWorkerSet and more), ModelMesh/multi-model serving, LocalModelCache,
  KEDA/OpenTelemetry autoscaling, the logger and batcher, explainers, gRPC, Knative (Serverless) mode, ingress/Gateway API
  exposure (disabled: `disableIngressCreation: true`).

## Notes from building Course 3 (`kubeflow-katib`)

Facts a later Kubeflow course can reuse (details in STATUS.md, decisions 75 onwards):

- Katib v0.19.0 (latest stable on 2026-12-02; the API group is `kubeflow.org/v1beta1`, the Experiment/Suggestion/Trial CRDs have **no schema**:
  `kubectl explain` shows nothing, validation is done by the controller's webhook and by the Suggestion service of the algorithm). It fits
  easily: `base/components/katib` vendors the whole `katib-standalone-postgres` install (CRDs 3 KB, controller, DB manager, PostgreSQL,
  webhook configurations) in three YAML files, with the controller, DB manager, PostgreSQL and the Trainer controller together under 200 MB.
  PostgreSQL (`postgres:17-alpine`, about 36 MB resident) is the smallest database Katib supports (MySQL is about 400 MB); the UI is left out.
  All images are multi-arch and pinned by index digest (`ghcr.io/kubeflow/katib/*:v0.19.0`).
- **No cert-manager and no openssl**: `init.certGenerator.enable: true` in the `KatibConfig` makes the controller create its certificate, write the
  Secret `katib-webhook-cert` and patch the `caBundle` of the webhook configurations `katib.kubeflow.org` (both must exist first: they are applied
  before the controller starts). The pod mutating webhook (`mutator.pod.katib.kubeflow.org`) has failurePolicy Fail and acts on pods of namespaces
  labelled `katib.kubeflow.org/metrics-collector-injection=enabled`: the `kubeflow` namespace is deliberately not labelled, and uninstall removes the
  webhook configurations before the controller.
- `trialResources` in the `KatibConfig` lists `TrainJob.v1alpha1.trainer.kubeflow.org` and `Job.v1.batch`. A CRD that is missing when the controller
  starts is skipped with a log line (restart needed later), so `course.yaml` installs `kubeflow-trainer` before `katib`. TrainJob Trials work as they
  are (the default success/failure conditions and primary pod labels `replicatedjob-name=node, job-completion-index=0` exist for TrainJob).
  Trainer v2.4.0's `OptimizationJob` is not used; Katib is the thing taught.
- Behaviour verified on the live cluster and relied on by the lessons: the StdOut collector rewrites the primary container's command to
  `sh -c "... 1>/var/log/katib/metrics.log 2>&1 && echo completed > ..."` (so the training container's own log is empty; read the sidecar
  `metrics-logger-and-collector`) and needs a `command`; the default filter is `name=value`; a Job with a missing objective ends
  `MetricsUnavailable` (counts as failed) and the DB row has the value `unavailable`; the File collector fails the Trial (not MetricsUnavailable)
  when the file does not exist; the pod webhook refuses pods when `primaryContainerName` is wrong (events on the Job, Trial stays Running);
  `kubectl get trial -o ...` keeps the rendered spec in `spec.runSpec` after the Job is gone; grid needs `step` for doubles and `maxTrialCount` at
  most the number of combinations (the Suggestion fails with the reason); skopt's `n_initial_points` defaults to 10 and `base_estimator` must be
  GP/RF/ET/GBRT; `random_state` gives the same random sequence only if the request sizes are equal (parallelTrialCount 1); median stop stalls an
  Experiment when Trials do not set `retain: true`; an Experiment can be extended only with `resumePolicy: LongRunning` or `FromVolume`; Kueue
  admits Katib Trials through the `kueue.x-k8s.io/queue-name` label in `trialSpec.metadata.labels`.
- Katib's timestamps: the training log lines start with `[2026-...Z]`, which is not RFC 3339, so metric rows get the zero time and "latest" is
  not reliable: lessons use `min`/`max`.
- Not taught: NAS (ENAS, DARTS), PBT, Hyperband, the Katib UI, the Python SDK, push-based collectors (`None`), TensorFlowEvent and Prometheus
  collectors, MySQL/external databases, `FromVolume` resume (needs a PVC per Suggestion), `metricStrategies`.
