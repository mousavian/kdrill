source "$KDRILL_HOME/courses/kubeflow-katib/lib.sh"
E=lr-search

check_eq "The namespace $KDRILL_NS allows the metrics collector (label $INJECT_LABEL)" enabled \
  "$(jp namespace/$KDRILL_NS '{.metadata.labels.katib\.kubeflow\.org/metrics-collector-injection}')"
why "Katib refuses Experiments in a namespace without it. kubectl label namespace $KDRILL_NS $INJECT_LABEL=enabled"
check "Experiment $E exists" kubectl get $EXP $E
why "kubectl apply -f manifests/experiment.yaml"
kubectl get $EXP $E >/dev/null 2>&1 || exit 1
check_eq "The objective is unchanged: minimize val_loss" "minimize val_loss" \
  "$(jp $EXP/$E '{.spec.objective.type} {.spec.objective.objectiveMetricName}')"
check_ge "It is allowed at least 4 Trials (spec.maxTrialCount)" 4 "$(jp $EXP/$E '{.spec.maxTrialCount}')"
check "A Suggestion $E exists and belongs to the Experiment" bash -c '[[ "$(kubectl get suggestion.kubeflow.org '$E' -o jsonpath="{.metadata.ownerReferences[0].name}")" == '$E' ]]'

if ! wait_exp $E 120; then
  check "The Experiment has finished ($(exp_progress $E); verify again in a few seconds, it takes about a minute)" false
  exit 1
fi
check_eq "The Experiment succeeded" True "$(exp_cond $E Succeeded)"
why "kubectl describe experiment $E  (and: kubectl get trials)"
check_eq "It stopped because it ran all its Trials" ExperimentMaxTrialsReached "$(exp_reason $E Succeeded)"
trials="$(exp_trials $E)"
n=$(printf '%s\n' "$trials" | grep -c .)
check_ge "At least 4 Trials ran" 4 "$n"
bad=0; lrs=""; sum=""
for t in $trials; do
  trial_owned_by_exp $t $E || bad=$((bad+1))
  [[ "$(trial_state $t)" == Succeeded ]] || bad=$((bad+1))
  lrs="$lrs $(trial_param $t lr)"
done
check_eq "Every Trial is owned by the Experiment and succeeded" 0 "$bad"
why "Trials come from the Suggestion, not from kubectl: do not create them or their Jobs by hand."
check_eq "Every Trial tried a different learning rate" "$n" "$(printf '%s\n' $lrs | sort -u | grep -c .)"
check "All learning rates lie in the search space [0.0005, 0.01]" bash -c 'for v in $1; do awk -v v="$v" "BEGIN{exit !(v>=0.0005 && v<=0.01)}" || exit 1; done' _ "$lrs"
miss=0
for t in $trials; do [[ "$(obs_rows $t val_loss)" -ge 1 ]] || miss=$((miss+1)); done
check_eq "The metrics collector stored val_loss for every Trial (Katib's database)" 0 "$miss"
why "The sidecar reads the training output of the primary container; see kubectl get pods (2/2 containers)."
best="$(best_trial $E val_loss)"
check_eq "The Experiment's optimal Trial ($(jp $EXP/$E '{.status.currentOptimalTrial.bestTrialName}')) is the one with the lowest val_loss ($best)" "$best" "$(jp $EXP/$E '{.status.currentOptimalTrial.bestTrialName}')"
