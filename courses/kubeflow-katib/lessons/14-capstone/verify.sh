source "$KDRILL_HOME/courses/kubeflow-katib/lib.sh"
E=capstone
CQ=clusterqueue.kueue.x-k8s.io/capstone-cq

check_eq "The ClusterQueue capstone-cq is unchanged" "$(baseline_get quota)" "$(jp $CQ '{.spec.resourceGroups}')"
check "Experiment $E exists" kubectl get $EXP $E
why "kubectl apply -f manifests/experiment.yaml"
kubectl get $EXP $E >/dev/null 2>&1 || exit 1
sp() { jp $EXP/$E "{.spec.$1}"; }
check_eq "Objective: minimize the training loss (loss)" "minimize loss" "$(sp objective.type) $(sp objective.objectiveMetricName)"
check_eq "Learning rate: a double on a log scale, 0.00002 to 0.01" "double logUniform 0.00002 0.01" \
  "$(jp $EXP/$E '{.spec.parameters[?(@.name=="lr")].parameterType} {.spec.parameters[?(@.name=="lr")].feasibleSpace.distribution} {.spec.parameters[?(@.name=="lr")].feasibleSpace.min} {.spec.parameters[?(@.name=="lr")].feasibleSpace.max}')"
check_eq "Layer count: an int from 1 to 3" "int 1 3" \
  "$(jp $EXP/$E '{.spec.parameters[?(@.name=="n_layer")].parameterType} {.spec.parameters[?(@.name=="n_layer")].feasibleSpace.min} {.spec.parameters[?(@.name=="n_layer")].feasibleSpace.max}')"
check "The search is seeded (random_state set)" test -n "$(jp $EXP/$E '{.spec.algorithm.algorithmSettings[?(@.name=="random_state")].value}')"
check_eq "Early stopping: medianstop" medianstop "$(sp earlyStopping.algorithmName)"
check_eq "The Trials are submitted to the queue capstone" capstone "$(jp $EXP/$E '{.spec.trialTemplate.trialSpec.metadata.labels.kueue\.x-k8s\.io/queue-name}')"
check "Budget: parallelTrialCount 4, at least 8 Trials, at most 2 failures" bash -c '(( $1 == 4 && $2 >= 8 && $3 <= 2 ))' _ "$(sp parallelTrialCount)" "$(sp maxTrialCount)" "$(sp maxFailedTrialCount)"
fail_fast

if ! wait_exp $E 220; then
  check "The Experiment has finished ($(exp_progress $E), $(exp_stat $E trialsEarlyStopped) early stopped; verify again, it takes two to three minutes)" false
  why "Everything started but it stays Running? Look at the Trials that are EarlyStopped."
  exit 1
fi
check_eq "The Experiment succeeded" True "$(exp_cond $E Succeeded)"
why "kubectl get trials,pods; kubectl describe trial NAME"
trials="$(exp_trials $E)"
check_ge "At least 8 Trials ran" 8 "$(printf '%s\n' "$trials" | grep -c .)"
check_eq "No Trial failed or lacked metrics" 0 "$(( $(exp_stat $E trialsFailed) + $(exp_stat $E trialsMetricsUnavailable) ))"
fail_fast
full=$(( $(jp $EXP/$E '{.spec.trialTemplate.trialSpec.spec.template.spec.containers[0].args[1]}') / 10 ))
bad=0; curve=0; types=0; nowl=0; events=""
for t in $trials; do
  s="$(trial_state $t)"
  [[ "$s" == Succeeded || "$s" == EarlyStopped ]] || bad=$((bad+1))
  rows="$(obs_rows $t loss)"
  if [[ "$s" == Succeeded ]]; then [[ "$rows" == "$full" ]] || curve=$((curve+1)); else (( rows >= 4 && rows < full )) || curve=$((curve+1)); fi
  [[ "$(trial_param $t n_layer)" =~ ^[1-3]$ ]] || types=$((types+1))
  w="$(wl_of Job $t)"
  if [[ -z "$w" ]]; then nowl=$((nowl+1)); else events="$events
$(wl_time $w Admitted) S
$(wl_time $w Finished) E"; fi
done
check_eq "Every Trial succeeded or was early stopped" 0 "$bad"
check_eq "Every Trial stored its loss curve (a full one, or a partial one if it was stopped early)" 0 "$curve"
why "One loss value per logged step: the filter must read the step lines and nothing else."
check_eq "Every Trial got an integer layer count from 1 to 3" 0 "$types"
check_eq "Every Trial's Job went through the queue (has a Kueue Workload, which stays only while the Job does)" 0 "$nowl"
why "The label on the Job template puts it in the queue; and a Job that is deleted when its Trial ends takes its Workload with it."
maxrun="$(printf '%s\n' "$events" | grep -E ' [SE]$' | sort -k1,1 -k2,2 | awk '$2=="S"{r++; if(r>m)m=r} $2=="E"{r--} END{print m+0}')"
check "Kueue admitted at most two Trials at once (at most $maxrun)" bash -c '(( $1 >= 1 && $1 <= 2 ))' _ "$maxrun"
sbest="$(best_trial $E loss)"
check_eq "The Experiment's optimal Trial is the succeeded Trial with the lowest loss ($sbest)" "$sbest" "$(jp $EXP/$E '{.status.currentOptimalTrial.bestTrialName}')"
check_eq "status.trialsEarlyStopped agrees with the Trials" "$(trials_of $E EarlyStopped | grep -c .)" "$(exp_stat $E trialsEarlyStopped)"
