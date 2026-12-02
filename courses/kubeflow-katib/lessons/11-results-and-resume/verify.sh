source "$KDRILL_HOME/courses/kubeflow-katib/lib.sh"
E=tune

check "Experiment $E exists" kubectl get $EXP $E
why "kubectl apply -f manifests/experiment.yaml"
kubectl get $EXP $E >/dev/null 2>&1 || exit 1
check_eq "Its resume policy is LongRunning (the only way to extend it later)" LongRunning "$(jp $EXP/$E '{.spec.resumePolicy}')"
why "The policy cannot be edited afterwards: delete the Experiment and apply it again with resumePolicy: LongRunning."
check_ge "It is allowed six Trials (spec.maxTrialCount)" 6 "$(jp $EXP/$E '{.spec.maxTrialCount}')"
why "Raise maxTrialCount (one of the editable budget fields) once its first three Trials are done."
if ! wait_exp $E 120; then
  check "The Experiment has finished ($(exp_progress $E); verify again in a few seconds)" false
  exit 1
fi
check_eq "The Experiment succeeded" True "$(exp_cond $E Succeeded)"
trials="$(exp_trials $E)"
check_eq "Six Trials ran" 6 "$(printf '%s\n' "$trials" | grep -c .)"
bad=0; for t in $trials; do [[ "$(trial_state $t)" == Succeeded ]] || bad=$((bad+1)); done
check_eq "All six succeeded" 0 "$bad"
rs="$(jp $EXP/$E '{.status.conditions[?(@.type=="Restarting")].lastTransitionTime}')"
check "The Experiment was restarted, not created again (it has a Restarting condition)" test -n "$rs"
why "Three Trials, then extend the same Experiment: kubectl patch ... maxTrialCount 6."
# the first three Trials finished before the fourth was created: the search paused at three and was extended
first_done=""; i=0; fourth=""
for t in $trials; do
  i=$((i+1))
  if (( i <= 3 )); then
    c="$(jp $TRIAL/$t '{.status.completionTime}')"
    [[ "$c" > "$first_done" ]] && first_done="$c"
  elif (( i == 4 )); then
    fourth="$(jp $TRIAL/$t '{.metadata.creationTimestamp}')"
  fi
done
check "The first three Trials had finished before the fourth was created (the search stopped at three and was extended)" bash -c '[[ -n "$1" && -n "$2" && ! "$2" < "$1" ]]' _ "$first_done" "$fourth"
why "Create the Experiment with three Trials and let it finish; only then raise maxTrialCount."
check_eq "One Suggestion served all six (spec.requests)" 6 "$(jp $SUG/$E '{.spec.requests}')"
fail_fast

best_lr="$(jp $EXP/$E '{.status.currentOptimalTrial.parameterAssignments[?(@.name=="lr")].value}')"
best_ly="$(jp $EXP/$E '{.status.currentOptimalTrial.parameterAssignments[?(@.name=="n_layer")].value}')"
best_vl="$(jp $EXP/$E '{.status.currentOptimalTrial.observation.metrics[?(@.name=="val_loss")].min}')"
info "the Experiment's best: lr=$best_lr n_layer=$best_ly val_loss=$best_vl"
J=final-train
check "Job $J exists" kubectl get job $J
why "Create it from the Experiment's result, after all six Trials are done."
kubectl get job $J >/dev/null 2>&1 || exit 1
c="job/$J"
args="$(jp $c '{.spec.template.spec.containers[0].args[*]}')"
farg() { printf '%s\n' $args | awk -v f="$1" 'p {print; exit} $0==f {p=1}'; }
check_eq "$J runs the tiny image with the train command" "kdrill.local/ml-tiny:0.1.0 train" "$(jp $c '{.spec.template.spec.containers[0].image} {.spec.template.spec.containers[0].command[0]}')"
check "It trains for 400 steps with seed 3" bash -c '[[ "$1" == 400 && "$2" == 3 ]]' _ "$(farg --steps)" "$(farg --seed)"
check "It uses the best learning rate ($best_lr) and layer count ($best_ly) of the Experiment" bash -c '
  awk -v a="$1" -v b="$2" "BEGIN{d=a-b; if(d<0)d=-d; exit !(a!=\"\" && b!=\"\" && d<0.000001)}" && [[ "$3" == "$4" && -n "$3" ]]' _ "$(farg --lr)" "$best_lr" "$(farg --n-layer)" "$best_ly"
why "Read them from status.currentOptimalTrial.parameterAssignments after the sixth Trial has finished."
if ! wait_job $J 80; then
  check "$J has completed ($(job_state $J); verify again in a few seconds)" false
  exit 1
fi
check_eq "$J completed" True "$(job_cond $J Complete)"
final="$(kubectl logs job/$J 2>/dev/null | grep 'done:' | grep -o '[ ]val_loss=[0-9.]*' | tail -n 1 | cut -d= -f2)"
check "400 steps beat the Trial's 100: val_loss $final is below $best_vl" float_lt "$final" "$best_vl"
