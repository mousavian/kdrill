source "$KDRILL_HOME/courses/kubeflow-katib/lib.sh"
E=budget

check "Experiment $E exists" kubectl get $EXP $E
why "kubectl apply -f manifests/experiment.yaml"
kubectl get $EXP $E >/dev/null 2>&1 || exit 1
check_eq "The goal is val_loss 3.2" "val_loss 3.2" "$(jp $EXP/$E '{.spec.objective.objectiveMetricName} {.spec.objective.goal}')"
check "At most two Trials at a time (parallelTrialCount is $(jp $EXP/$E '{.spec.parallelTrialCount}'))" bash -c '(( $1 >= 1 && $1 <= 2 ))' _ "$(jp $EXP/$E '{.spec.parallelTrialCount}')"
check_ge "Up to twelve Trials are allowed in total (maxTrialCount)" 12 "$(jp $EXP/$E '{.spec.maxTrialCount}')"
mem="$(jp $EXP/$E '{.spec.trialTemplate.trialSpec.spec.template.spec.containers[0].resources.limits.memory}')"
check "The memory limit of the training container is above what it uses (it is ${mem:-unset}; the run needs about 400 MB)" bash -c '
  m="$1"; [[ -z "$m" ]] && exit 0
  case "$m" in *Gi) n=$(( ${m%Gi} * 1024 ));; *Mi) n=${m%Mi};; *) n=0;; esac; (( n >= 600 ))' _ "$mem"
why "Look at the pods of the failed Trials (kubectl get pods, kubectl describe pod): what happened to the training container? Resources are not a budget field: delete the Experiment and apply it again."

if ! wait_exp $E 100; then
  check "The Experiment has finished ($(exp_progress $E); verify again in a few seconds)" false
  exit 1
fi
check_eq "The Experiment succeeded" True "$(exp_cond $E Succeeded)"
why "kubectl describe experiment $E; kubectl get trials; kubectl describe trial NAME"
check_eq "... because a Trial reached the goal" ExperimentGoalReached "$(exp_reason $E Succeeded)"
n=$(exp_stat $E trials)
check "It stopped early: $n Trials of at most 12 (fewer than maxTrialCount)" bash -c '(( $1 >= 1 && $1 < 12 ))' _ "$n"
check_eq "No Trial failed" 0 "$(exp_stat $E trialsFailed)"
best="$(jp $EXP/$E '{.status.currentOptimalTrial.observation.metrics[?(@.name=="val_loss")].min}')"
check "The best val_loss ($best) is at or below the goal" float_lt "$best" 3.2001
trials="$(exp_trials $E)"
miss=0; for t in $trials; do [[ "$(trial_state $t)" == Succeeded ]] && { [[ "$(obs_rows $t val_loss)" -ge 1 ]] || miss=$((miss+1)); }; done
check_eq "Every succeeded Trial has val_loss in Katib's database" 0 "$miss"
