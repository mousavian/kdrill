# Helpers for the kubeflow-katib course. Lesson scripts source this file:
#   source "$KDRILL_HOME/courses/kubeflow-katib/lib.sh"
# common.sh (check, jp, wait_until, ...) is already loaded at that point.
# Written for bash 3.2: no associative arrays, no mapfile.
#
# It builds on the training-platform helpers (ML_IMAGE, lesson_prep, apply_labelled and the Kueue helpers, ...):
# every trial runs the tiny character-level GPT in the same image, kdrill.local/ml-tiny. It also uses the
# kubeflow-trainer helpers where a trial is a TrainJob.
source "$KDRILL_HOME/courses/training-platform/lib.sh"

KB_DIR="$KDRILL_HOME/courses/kubeflow-katib"
EXP=experiment.kubeflow.org
TRIAL=trial.kubeflow.org
SUG=suggestion.kubeflow.org
TJ=trainjob.trainer.kubeflow.org
INJECT_LABEL=katib.kubeflow.org/metrics-collector-injection

# ------------------------------------------------------------ namespace ----
# label_ns - allow Katib to inject its metrics collector into pods of the lesson namespace
label_ns() { kubectl label namespace "$KDRILL_NS" "$INJECT_LABEL=enabled" --overwrite >/dev/null; }

# ------------------------------------------------------------- experiment ----
# exp_cond EXPERIMENT TYPE -> "True"/"False" for a condition (Created, Running, Restarting, Succeeded, Failed)
exp_cond() { jp "$EXP/$1" "{.status.conditions[?(@.type==\"$2\")].status}"; }
# exp_reason EXPERIMENT TYPE -> the condition's reason
exp_reason() { jp "$EXP/$1" "{.status.conditions[?(@.type==\"$2\")].reason}"; }
# exp_state EXPERIMENT -> missing | succeeded | failed | restarting | running | created
exp_state() {
  if ! kubectl get "$EXP" "$1" >/dev/null 2>&1; then echo missing; return; fi
  [[ "$(exp_cond "$1" Succeeded)" == True ]] && { echo succeeded; return; }
  [[ "$(exp_cond "$1" Failed)" == True ]] && { echo failed; return; }
  [[ "$(exp_cond "$1" Restarting)" == True ]] && { echo restarting; return; }
  [[ "$(exp_cond "$1" Running)" == True ]] && { echo running; return; }
  echo created
}
# wait_exp EXPERIMENT SECONDS -> poll until the Experiment has succeeded or failed
wait_exp() {
  local end=$((SECONDS + $2)) s
  while (( SECONDS < end )); do
    s="$(exp_state "$1")"
    [[ "$s" == succeeded || "$s" == failed ]] && return 0
    sleep 3
  done
  return 1
}
# exp_stat EXPERIMENT FIELD -> a number from .status (trials, trialsSucceeded, trialsFailed, trialsEarlyStopped,
# trialsRunning, trialsKilled, trialsMetricsUnavailable); 0 when absent
exp_stat() { local v; v="$(jp "$EXP/$1" "{.status.$2}")"; echo "${v:-0}"; }
# exp_progress EXPERIMENT -> "N of M trials done, S succeeded" for waiting messages
exp_progress() {
  echo "$(exp_state "$1"): $(exp_stat "$1" trials) trials started, $(exp_stat "$1" trialsSucceeded) succeeded, $(exp_stat "$1" trialsFailed) failed"
}
# exp_trials EXPERIMENT -> names of the Trials, oldest first
exp_trials() {
  kubectl get "$TRIAL" -l "katib.kubeflow.org/experiment=$1" --sort-by=.metadata.creationTimestamp \
    -o jsonpath='{range .items[*]}{.metadata.name}{"\n"}{end}' 2>/dev/null
}
# trial_state TRIAL -> the type of the last condition (Created, Running, Succeeded, Failed, EarlyStopped, MetricsUnavailable)
trial_state() { jp "$TRIAL/$1" '{.status.conditions[-1:].type}'; }
# trial_param TRIAL PARAMETER -> the value Katib assigned
trial_param() { jp "$TRIAL/$1" "{.spec.parameterAssignments[?(@.name==\"$2\")].value}"; }
# trial_args TRIAL -> the arguments of the first container of the rendered Job, one line, space separated
# (the Trial keeps the rendered trial spec in spec.runSpec, also after the Job is gone)
trial_args() { jp "$TRIAL/$1" '{.spec.runSpec.spec.template.spec.containers[0].args[*]}'; }
# trial_arg TRIAL FLAG -> the value following FLAG (e.g. --lr) in trial_args
trial_arg() { trial_args "$1" | tr ' ' '\n' | awk -v f="$2" 'p {print; exit} $0==f {p=1}'; }
# trial_metric TRIAL NAME KIND -> an observation value (min, max or latest) of the Trial
trial_metric() { jp "$TRIAL/$1" "{.status.observation.metrics[?(@.name==\"$2\")].$3}"; }
# trial_owned_by_exp TRIAL EXPERIMENT -> success when the Trial is controlled by the Experiment
trial_owned_by_exp() {
  [[ "$(jp "$TRIAL/$1" '{.metadata.ownerReferences[?(@.controller==true)].kind}')" == Experiment ]] \
    && [[ "$(jp "$TRIAL/$1" '{.metadata.ownerReferences[?(@.controller==true)].name}')" == "$2" ]]
}
# trials_of EXPERIMENT STATE -> names of the Trials whose last condition is STATE
trials_of() {
  local t
  for t in $(exp_trials "$1"); do [[ "$(trial_state "$t")" == "$2" ]] && echo "$t"; done
  return 0
}
# best_trial EXPERIMENT METRIC -> the succeeded Trial with the lowest MIN of METRIC (what "minimize" means)
best_trial() {
  local t v
  for t in $(trials_of "$1" Succeeded); do
    v="$(trial_metric "$t" "$2" min)"
    [[ -n "$v" ]] && echo "$v $t"
  done | sort -g | head -n 1 | awk '{print $2}'
}

# --------------------------------------------------------- the database ----
# katib_sql "SQL" -> rows from the Katib database (PostgreSQL), unaligned, no header
katib_sql() { kubectl -n kubeflow exec deploy/katib-postgres -- psql -U katib -d katib -tA -c "$1" 2>/dev/null; }
# obs_rows TRIAL METRIC -> how many numeric values of METRIC the metrics collector reported for the Trial
obs_rows() { katib_sql "select count(*) from observation_logs where trial_name='$1' and metric_name='$2' and value ~ '^-?[0-9]'" | tr -d ' '; }

# --------------------------------------------------------------- cleanup ----
# Experiments (and with them Suggestions, Trials, Jobs, TrainJobs) go first, while the controller still runs: the Trials
# carry a finalizer that deletes their rows in the database.
katib_cleanup() {
  kubectl delete "$EXP" --all -n "$KDRILL_NS" --ignore-not-found --timeout=90s >/dev/null 2>&1 || true
  local o
  for o in $(kubectl get "$TRIAL,$SUG" -n "$KDRILL_NS" -o name 2>/dev/null); do
    kubectl patch "$o" -n "$KDRILL_NS" --type=merge -p '{"metadata":{"finalizers":null}}' >/dev/null 2>&1 || true
  done
  kubectl delete "$TJ" --all -n "$KDRILL_NS" --ignore-not-found --timeout=60s >/dev/null 2>&1 || true
  return 0
}
# fail_fast - stop verify here when a check above has already failed (do not make the learner wait for a long run)
fail_fast() { if (( _KD_FAIL > 0 )); then exit 1; fi; return 0; }

# ----------------------------------------------------------------- images ----
# The images Katib starts on demand (pinned in base/components/katib/katib.yaml): pulled once at course start so that
# an Experiment never waits on a registry for its Suggestion service or its metrics-collector sidecar.
KATIB_IMAGES="
ghcr.io/kubeflow/katib/file-metrics-collector:v0.19.0@sha256:0616af2111b2c6029105ac4670e1e94a0ceb7ba02ddb06a8cee3a687fde1514c
ghcr.io/kubeflow/katib/suggestion-hyperopt:v0.19.0@sha256:4ec9b73d41ef154f826e5c71b72da45fc03c5ce4e55fd4584efdaac18b51f164
ghcr.io/kubeflow/katib/suggestion-optuna:v0.19.0@sha256:04a71f288d04251835846b87d18a9fcf816eb59003d282555dc3d94412c879c7
ghcr.io/kubeflow/katib/suggestion-skopt:v0.19.0@sha256:983f367de60aa52b8cce0f1297b48f4ad9d9d409399d6a4d4e586af635075f87
ghcr.io/kubeflow/katib/earlystopping-medianstop:v0.19.0@sha256:e72e123472bd9e0dc8a491a14ab838cc03c55c8abe1a59ae79791952cc32cedd
"
ensure_katib_images() {
  local node="k3d-${KDRILL_CLUSTER:-kdrill}-server-0" img
  command -v docker >/dev/null 2>&1 || return 0
  for img in $KATIB_IMAGES; do
    if ! docker exec "$node" crictl inspecti "$img" >/dev/null 2>&1; then
      info "pulling ${img%%@*}"
      docker exec "$node" crictl pull "$img" >/dev/null 2>&1 || info "(could not pre-pull $img; the kubelet will pull it)"
    fi
  done
  return 0
}

# ----------------------------------------------------------------- TrainJob ----
# tj_owns_jobset TRAINJOB -> success when JobSet TRAINJOB is controlled by the TrainJob (not hand-made)
tj_owns_jobset() {
  [[ "$(jp "jobset.jobset.x-k8s.io/$1" '{.metadata.ownerReferences[?(@.controller==true)].kind}')" == TrainJob ]]
}
