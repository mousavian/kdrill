source "$KDRILL_HOME/courses/kubeflow-katib/lib.sh"
E=file-metrics

check "Experiment $E exists" kubectl get $EXP $E
why "kubectl apply -f manifests/experiment.yaml"
kubectl get $EXP $E >/dev/null 2>&1 || exit 1
check_eq "The Experiment uses the File collector on /katib/train.log" "File /katib/train.log" \
  "$(jp $EXP/$E '{.spec.metricsCollectorSpec.collector.kind} {.spec.metricsCollectorSpec.source.fileSystemPath.path}')"
check_eq "The objective is unchanged: minimize val_loss" "minimize val_loss" "$(jp $EXP/$E '{.spec.objective.type} {.spec.objective.objectiveMetricName}')"
check_eq "The Trials' Jobs are retained (trialTemplate.retain), so that their pods can be read" true "$(jp $EXP/$E '{.spec.trialTemplate.retain}')"

if ! wait_exp $E 100; then
  check "The Experiment has finished ($(exp_progress $E); verify again in a few seconds)" false
  exit 1
fi
check_eq "The Experiment succeeded" True "$(exp_cond $E Succeeded)"
why "kubectl get pods; kubectl logs POD -c metrics-logger-and-collector  (Failed to collect logs: no such file...)"
trials="$(exp_trials $E)"
check_ge "At least 3 Trials ran" 3 "$(printf '%s\n' "$trials" | grep -c .)"
bad=0; nolog=0; wrapped=0; badpath=0; nometric=0; mism=0
for t in $trials; do
  [[ "$(trial_state $t)" == Succeeded ]] || bad=$((bad+1))
  pod="$(kubectl get pods -l "job-name=$t" -o jsonpath='{.items[0].metadata.name}' 2>/dev/null)"
  if [[ -z "$pod" ]]; then nolog=$((nolog+1)); continue; fi
  kubectl logs "$pod" -c train 2>/dev/null | grep -q 'done: step' || nolog=$((nolog+1))
  jp pod/$pod '{.spec.containers[?(@.name=="train")].args}' | grep -q '/var/log/katib/metrics.log' && wrapped=$((wrapped+1))
  jp pod/$pod '{.spec.containers[?(@.name=="metrics-logger-and-collector")].args}' | grep -q '"/katib/train.log"' || badpath=$((badpath+1))
  v="$(trial_metric $t val_loss min)"
  [[ "$v" =~ ^[0-9]+(\.[0-9]+)?$ ]] || nometric=$((nometric+1))
  printed="$(kubectl logs "$pod" -c train 2>/dev/null | grep 'done:' | grep -o '[ ]val_loss=[0-9.]*' | tail -n 1 | cut -d= -f2)"
  [[ "$printed" == "$v" ]] || mism=$((mism+1))
done
check_eq "Every Trial succeeded" 0 "$bad"
check_eq "The training container's own log shows the whole run (kubectl logs POD -c train)" 0 "$nolog"
why "The training must still print to stdout: tee the output into the file."
check_eq "Katib did not redirect the training output (File collector: the command is yours)" 0 "$wrapped"
check_eq "The sidecar was pointed at /katib/train.log" 0 "$badpath"
check_eq "Every Trial has a numeric val_loss in status.observation" 0 "$nometric"
check_eq "... and it is the value the training printed" 0 "$mism"
