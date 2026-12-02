source "$KDRILL_HOME/courses/kubeflow-katib/lib.sh"
E=curve

check "Experiment $E exists" kubectl get $EXP $E
why "kubectl apply -f manifests/experiment.yaml"
kubectl get $EXP $E >/dev/null 2>&1 || exit 1
check_eq "The objective is still the per-step training loss: minimize loss" "minimize loss" "$(jp $EXP/$E '{.spec.objective.type} {.spec.objective.objectiveMetricName}')"
check "The Experiment sets its own filter (spec.metricsCollectorSpec.source.filter.metricsFormat)" test -n "$(jp $EXP/$E '{.spec.metricsCollectorSpec.source.filter.metricsFormat[0]}')"
why "The default filter reads name=value; the training prints 'step 40/100 loss 3.7710'. Spec fields cannot be edited: delete the Experiment and apply it again."
check_eq "The collector is the StdOut collector" StdOut "$(jp $EXP/$E '{.spec.metricsCollectorSpec.collector.kind}')"

if ! wait_exp $E 100; then
  check "The Experiment has finished ($(exp_progress $E); verify again in a few seconds)" false
  exit 1
fi
check_eq "The Experiment succeeded" True "$(exp_cond $E Succeeded)"
why "kubectl get trials; the sidecar finds no 'loss' metric in the log lines"
trials="$(exp_trials $E)"
check_ge "At least 3 Trials ran" 3 "$(printf '%s\n' "$trials" | grep -c .)"
bad=0; wrong=0; flat=0; spread=0
for t in $trials; do
  [[ "$(trial_state $t)" == Succeeded ]] || bad=$((bad+1))
  steps="$(trial_arg $t --steps)"; every="$(trial_arg $t --log-every)"
  want=$(( steps / every ))
  [[ "$(obs_rows $t loss)" == "$want" ]] || wrong=$((wrong+1))
  first="$(katib_sql "select value from observation_logs where trial_name='$t' and metric_name='loss' order by id limit 1")"
  last="$(katib_sql "select value from observation_logs where trial_name='$t' and metric_name='loss' order by id desc limit 1")"
  float_lt "$last" "$first" || flat=$((flat+1))
  mx="$(trial_metric $t loss max)"; mn="$(trial_metric $t loss min)"
  float_lt "$mn" "$mx" || spread=$((spread+1))
done
check_eq "Every Trial succeeded" 0 "$bad"
check_eq "Every Trial stored one loss value per logged step (steps / log-every rows, no more: val_loss is not a loss)" 0 "$wrong"
why "The regular expression must match the step lines only; the last step line also contains 'val_loss 2.87'."
check_eq "The stored curves go down (last value below the first)" 0 "$flat"
check_eq "status.observation summarises the curve (min below max)" 0 "$spread"
