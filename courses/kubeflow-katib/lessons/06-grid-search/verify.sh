source "$KDRILL_HOME/courses/kubeflow-katib/lib.sh"
E=grid-search

check "Experiment $E exists" kubectl get $EXP $E
why "kubectl apply -f manifests/experiment.yaml"
kubectl get $EXP $E >/dev/null 2>&1 || exit 1
check_eq "It uses the grid algorithm and still minimizes val_loss" "grid minimize val_loss" \
  "$(jp $EXP/$E '{.spec.algorithm.algorithmName} {.spec.objective.type} {.spec.objective.objectiveMetricName}')"
check_eq "maxTrialCount is 6 (3 learning rates x 2 layer counts)" 6 "$(jp $EXP/$E '{.spec.maxTrialCount}')"

if ! wait_exp $E 100; then
  check "The Experiment has finished ($(exp_progress $E); verify again in a few seconds)" false
  exit 1
fi
check_eq "The Experiment succeeded" True "$(exp_cond $E Succeeded)"
why "kubectl describe suggestion $E | tail -15  (the grid service says what is wrong with the search space)"
fail_fast
trials="$(exp_trials $E)"
check_eq "Six Trials ran" 6 "$(printf '%s\n' "$trials" | grep -c .)"
combos=""; bad=0; args=0
for t in $trials; do
  [[ "$(trial_state $t)" == Succeeded ]] || bad=$((bad+1))
  lr="$(awk -v v="$(trial_param $t lr)" 'BEGIN{printf "%.4f", v}')"
  combos="$combos $lr/$(trial_param $t n_layer)"
  [[ "$(trial_arg $t --n-layer)" == "$(trial_param $t n_layer)" ]] || args=$((args+1))
done
check_eq "Every Trial succeeded" 0 "$bad"
check_eq "The Trials cover the grid exactly: every combination of lr {0.002, 0.005, 0.008} and n_layer {1, 2} once" \
  "0.0020/1 0.0020/2 0.0050/1 0.0050/2 0.0080/1 0.0080/2" "$(printf '%s\n' $combos | sort | paste -sd' ' -)"
why "kubectl get trials -o custom-columns=NAME:.metadata.name,LR:.spec.parameterAssignments[0].value,LAYERS:.spec.parameterAssignments[1].value"
check_eq "Every Trial's Job got its own layer count" 0 "$args"
best="$(best_trial $E val_loss)"
check_eq "status.currentOptimalTrial names the Trial with the lowest val_loss ($best)" "$best" "$(jp $EXP/$E '{.status.currentOptimalTrial.bestTrialName}')"
