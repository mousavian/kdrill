source "$KDRILL_HOME/courses/kubeflow-katib/lib.sh"
E=sweep

check "Experiment $E exists" kubectl get $EXP $E
why "kubectl apply -f manifests/experiment.yaml"
kubectl get $EXP $E >/dev/null 2>&1 || exit 1
obj="$(jp $EXP/$E '{.spec.objective.objectiveMetricName}')"
check "The objective metric is one the training run prints (val_loss or final_loss; it is $obj)" bash -c '[[ "$1" == val_loss || "$1" == final_loss ]]' _ "$obj"
why "Look at the sidecar's log of a Trial pod: which names does the training print? Spec fields cannot be edited: delete the Experiment and apply it again."
check_eq "The objective is still minimized" minimize "$(jp $EXP/$E '{.spec.objective.type}')"
check_ge "The Experiment is allowed 3 Trials" 3 "$(jp $EXP/$E '{.spec.maxTrialCount}')"

if ! wait_exp $E 100; then
  check "The Experiment has finished ($(exp_progress $E); verify again in a few seconds)" false
  exit 1
fi
check_eq "The Experiment succeeded" True "$(exp_cond $E Succeeded)"
why "kubectl get trials; kubectl describe trial NAME; kubectl logs POD -c metrics-logger-and-collector"
trials="$(exp_trials $E)"
n=$(printf '%s\n' "$trials" | grep -c .)
check_ge "At least 3 Trials ran" 3 "$n"
bad=0; nometric=0; cmd=0; fake=0
for t in $trials; do
  [[ "$(trial_state $t)" == Succeeded ]] || bad=$((bad+1))
  v="$(trial_metric $t "$obj" min)"
  [[ "$v" =~ ^[0-9]+(\.[0-9]+)?$ ]] || nometric=$((nometric+1))
  [[ "$(jp $TRIAL/$t '{.spec.runSpec.spec.template.spec.containers[0].command[0]}')" == train ]] || cmd=$((cmd+1))
  pod="$(kubectl get pods -l "job-name=$t" -o jsonpath='{.items[0].metadata.name}' 2>/dev/null)"
  if [[ -n "$pod" ]]; then
    printed="$(kubectl logs "$pod" -c metrics-logger-and-collector 2>/dev/null | grep 'done:' | grep -o "[ ]$obj=[0-9.]*" | tail -n 1 | cut -d= -f2)"
    [[ -z "$printed" || "$printed" == "$v" ]] || fake=$((fake+1))
  fi
done
check_eq "Every Trial succeeded" 0 "$bad"
check_eq "Every Trial has a numeric value for $obj (status.observation)" 0 "$nometric"
why "The sidecar looks for name=value pairs for the metric names of the Experiment."
check_eq "The training command is still the plain train command (metrics are not faked in a shell wrapper)" 0 "$cmd"
check_eq "The stored value equals the one the training run printed" 0 "$fake"
miss=0; for t in $trials; do [[ "$(obs_rows $t "$obj")" -ge 1 ]] || miss=$((miss+1)); done
check_eq "Katib's database holds $obj for every Trial" 0 "$miss"
