source "$KDRILL_HOME/courses/kubeflow-katib/lib.sh"
E=early-stop

check "Experiment $E exists" kubectl get $EXP $E
why "kubectl apply -f manifests/experiment.yaml"
kubectl get $EXP $E >/dev/null 2>&1 || exit 1
check_eq "It uses the medianstop early stopping rule on the training loss" "medianstop loss" \
  "$(jp $EXP/$E '{.spec.earlyStopping.algorithmName} {.spec.objective.objectiveMetricName}')"
check_eq "The search is still ten Trials of 200 steps" "10 200" "$(jp $EXP/$E '{.spec.maxTrialCount} {.spec.trialTemplate.trialSpec.spec.template.spec.containers[0].args[1]}')"
check_eq "The Trials' Jobs are retained (trialTemplate.retain)" true "$(jp $EXP/$E '{.spec.trialTemplate.retain}')"
why "Without it the Experiment never finishes once a Trial is early stopped: delete the Experiment, add retain: true, apply it again."

if ! wait_exp $E 200; then
  check "The Experiment has finished ($(exp_progress $E), $(exp_stat $E trialsEarlyStopped) early stopped; verify again in a few seconds, it takes two to three minutes)" false
  why "All Trials started and finished but the Experiment stays Running? Look at an EarlyStopped Trial's status: kubectl get trial NAME -o yaml"
  exit 1
fi
check_eq "The Experiment succeeded" True "$(exp_cond $E Succeeded)"
check_eq "... by running all ten Trials" ExperimentMaxTrialsReached "$(exp_reason $E Succeeded)"
trials="$(exp_trials $E)"
check_eq "Ten Trials ran" 10 "$(printf '%s\n' "$trials" | grep -c .)"
stopped="$(trials_of $E EarlyStopped)"
ns=$(printf '%s\n' $stopped | grep -c .)
check_ge "At least one Trial was early stopped (EarlyStopped condition)" 1 "$ns"
why "The rule only reaches Trials created after min_trials_required Trials have succeeded."
check_eq "status.trialsEarlyStopped matches" "$ns" "$(exp_stat $E trialsEarlyStopped)"
fail_fast
full=$(( $(jp $EXP/$E '{.spec.trialTemplate.trialSpec.spec.template.spec.containers[0].args[1]}') / 10 ))
bad=0; norules=0; short=0; nolast=0; done_log=0; notover=0
for t in $stopped; do
  rule="$(jp $TRIAL/$t '{.spec.earlyStoppingRules[0].value}')"
  [[ -n "$rule" ]] || norules=$((norules+1))
  rows="$(obs_rows $t loss)"
  (( rows >= 4 && rows < full )) || short=$((short+1))
  [[ -n "$(trial_metric $t loss max)" ]] || nolast=$((nolast+1))
  float_lt "$rule" "$(trial_metric $t loss max)" || notover=$((notover+1))
  pod="$(kubectl get pods -l "job-name=$t" -o jsonpath='{.items[0].metadata.name}' 2>/dev/null)"
  [[ -n "$pod" ]] && kubectl logs "$pod" -c metrics-logger-and-collector 2>/dev/null | grep -q 'done: step' && done_log=$((done_log+1))
done
check_eq "Every early-stopped Trial carries a stop rule (spec.earlyStoppingRules)" 0 "$norules"
check_eq "... was stopped part way: 4 or more but fewer than $full loss values stored" 0 "$short"
check_eq "... has an observation (the values it reported before it was stopped)" 0 "$nolast"
check_eq "... was stopped because its loss was above the median in the rule" 0 "$notover"
check_eq "... never reached the end of its training run" 0 "$done_log"
fullbad=0
for t in $(trials_of $E Succeeded); do [[ "$(obs_rows $t loss)" == "$full" ]] || fullbad=$((fullbad+1)); done
check_eq "Trials that were not stopped reported all $full loss values" 0 "$fullbad"
check_eq "No Trial failed (stopping early is not a failure)" 0 "$(exp_stat $E trialsFailed)"
