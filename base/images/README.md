# Shared lab images

Images that more than one course needs and that must be built locally (they are
never pushed anywhere). Each lives in its own folder with a `Dockerfile` and a
`build.sh` that builds for the host architecture, tags `kdrill.local/<name>:<version>`
and imports it into the cluster with `k3d image import -c "$KDRILL_CLUSTER"`.
`build.sh` must be idempotent: skip the build when the tag already exists in
Docker, and always (re)import, because a nuked cluster loses imported images.

## tiny-model (`kdrill.local/tiny-model:0.1.0`)

Created by the kubeflow-kserve course. `FROM python:3.13-alpine` (pinned by digest, linux/amd64 and linux/arm64), standard
library only, about 70 MB; `build.sh` builds it with a plain `docker build` (no pip, no extra downloads) and imports it into the
cluster; the `tiny-model-image` component runs it on `course start`. Bump `TINY_MODEL_VERSION` in `build.sh` when the
contents change (the build is skipped when the tag exists).

- `/app/server.py` (the image's entry point): a nearest-centroid classifier on four numbers (the "iris" flower model, a small
  `model.json` found under `--model_dir`, default `/mnt/models`) that serves the KServe **v1** (`/v1/models/NAME:predict`) and **v2**
  (`/v2/models/NAME/infer`, health, ready, metadata) protocols plus `/metrics`. Flags: `--model_name`, `--model_dir`,
  `--http_port`, `--builtin`. Environment knobs used by lessons: `LOAD_DELAY`, `LOAD_MEMORY_MB`, `PREDICT_COST_MS`,
  `SERVED_BY` (header `X-Served-By`), `MODEL_VERSION_LABEL`, `TERM_GRACE`. Every reply carries the model version
  (`X-Model-Version`).
- `/app/transformer.py`: a KServe-style transformer (millimetres to centimetres, class numbers to names); it takes the arguments
  KServe adds to a custom transformer (`--model_name`, `--predictor_host`, `--http_port`).

## ml-tiny (`kdrill.local/ml-tiny:0.1.0`)

Created by the training-platform course (then called training); later courses (fine-tuning, kubeflow) reuse
it and extend it without breaking it (bump `ML_TINY_VERSION` in `build.sh`
when the contents change, because `build.sh` skips the build when the tag
exists). The `ml-tiny-image` component runs `build.sh` on `course start`.

- `python:3.13-slim` (pinned by digest), PyTorch 2.15.0+cpu from PyTorch's CPU
  wheel index (it has both linux/amd64 and linux/arm64 wheels; the plain PyPI
  Linux wheels pull in several GB of CUDA libraries on both architectures),
  numpy, boto3. Test binaries and headers are removed from the torch wheel.
- `/opt/ml-tiny/app`: `model.py` (character-level GPT, about 354,000
  parameters by default), `train.py`, `sample.py`, `prepare.py`, `serve.py`,
  `mlt.py` (inspection tool used by verify scripts), `store.py` (directory or
  `s3://` storage). Each has a wrapper on the PATH: `train`, `sample`,
  `prepare`, `serve`, `mlt`. `train --help` lists every flag and the
  environment variable that sets it.
- Corpus: Tiny Shakespeare (1.1 MB, public domain), downloaded at build time
  with a pinned sha256, as plain text in `/opt/ml-tiny/data/` and gzipped in
  `/opt/ml-tiny/datasets/`. Nothing is downloaded at lesson time.
- Measured (amd64 build, Linux host): 232 MB compressed, about 810 MB unpacked.
  The default run (2000 steps, batch 32) takes 93 s on 2 CPUs and peaks at
  400 MB RSS; batch 512 needs about 1.1 GB.
- Behind a TLS-inspecting proxy: `KDRILL_BUILD_CA=/path/ca.pem` passes an extra
  CA bundle to pip as a build secret; `HTTPS_PROXY` is passed to the build.

## ml-dev (`kdrill.local/ml-dev:0.1.0`)

For **local courses** (`kind: local`, currently llm-from-zero): plain Python, no cluster. `build.sh`
runs a plain `docker build` (skipped when the tag exists) and does **not** import anything into k3d;
the engine runs it on demand (`image_build:` in `course.yaml`) before `kdrill start` and `kdrill py`.

- `python:3.13-slim` (pinned by digest), PyTorch 2.15.0+cpu from the CPU wheel index, numpy 2.4.6,
  pytest 9.2.0, tqdm 4.70.1, matplotlib 3.11.2 (headless, for saved plots only). No Jupyter.
- `/opt/kdrill/kdreport.py`: the pytest plugin behind `kd_pytest` (one check line per test, no
  tracebacks, a per-test time limit). Changing it needs a new image tag (bump `ML_DEV_VERSION` in
  `build.sh` and `image:` in the course), because the build is skipped when the tag exists.
- Measured (amd64 build, Linux host): about 1.1 GB unpacked in Docker, built in about 100 s on a
  fast link. `kdrill py` runs it as the host user with `--cpus 2 --memory 1536m` (lite) and no network.
- Behind a TLS-inspecting proxy: `KDRILL_BUILD_CA=/path/ca.pem` and `HTTPS_PROXY` work as for ml-tiny.
