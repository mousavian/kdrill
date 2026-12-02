source "$KDRILL_HOME/courses/kubeflow-katib/lib.sh"
A=rand-a; B=rand-b

for E in $A $B; do
  check "Experiment $E exists" kubectl get $EXP $E
  why "rand-b is rand-a under another name: write it and apply it."
done
kubectl get $EXP $A >/dev/null 2>&1 && kubectl get $EXP $B >/dev/null 2>&1 || exit 1
sa="$(jp $EXP/$A '{.spec.algorithm.algorithmSettings[?(@.name=="random_state")].value}')"
sb="$(jp $EXP/$B '{.spec.algorithm.algorithmSettings[?(@.name=="random_state")].value}')"
check "Both set random_state, to the same value (rand-a: ${sa:-none}, rand-b: ${sb:-none})" bash -c '[[ -n "$1" && "$1" == "$2" ]]' _ "$sa" "$sb"
why "spec.algorithm.algorithmSettings: [{name: random_state, value: \"42\"}]"
for E in $A $B; do
  check_eq "$E: random algorithm, lr on a log scale (distribution logUniform)" "random logUniform" \
    "$(jp $EXP/$E '{.spec.algorithm.algorithmName} {.spec.parameters[?(@.name=="lr")].feasibleSpace.distribution}')"
  check_eq "$E: the same range 0.00005 to 0.01, 4 Trials, one at a time" "0.00005 0.01 4 1" \
    "$(jp $EXP/$E '{.spec.parameters[?(@.name=="lr")].feasibleSpace.min} {.spec.parameters[?(@.name=="lr")].feasibleSpace.max} {.spec.maxTrialCount} {.spec.parallelTrialCount}')"
done
why "Specs cannot be edited: delete the Experiment and apply it again. One Trial at a time keeps the request sizes, and with them the random sequence, the same."
fail_fast

for E in $A $B; do
  if ! wait_exp $E 150; then
    check "$E has finished ($(exp_progress $E); verify again in a few seconds, it takes about a minute and a half)" false
    exit 1
  fi
  check_eq "$E succeeded" True "$(exp_cond $E Succeeded)"
done
la=""; lb=""; bad=0
for t in $(exp_trials $A); do la="$la $(trial_param $t lr)"; [[ "$(trial_state $t)" == Succeeded ]] || bad=$((bad+1)); done
for t in $(exp_trials $B); do lb="$lb $(trial_param $t lr)"; [[ "$(trial_state $t)" == Succeeded ]] || bad=$((bad+1)); done
check_eq "All Trials of both Experiments succeeded" 0 "$bad"
check_eq "Four different learning rates in rand-a" 4 "$(printf '%s\n' $la | sort -u | grep -c .)"
check_eq "rand-a and rand-b tried the same learning rates" "$(printf '%s\n' $la | sort | paste -sd' ' -)" "$(printf '%s\n' $lb | sort | paste -sd' ' -)"
why "Same seed, same search space: the Suggestion services must produce the same sequence."
