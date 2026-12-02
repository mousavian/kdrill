source "$KDRILL_HOME/courses/kubeflow-katib/lib.sh"
E=trainjob-search
CTR=clustertrainingruntime.trainer.kubeflow.org

check_eq "The platform's runtime tiny-gpt is unchanged" "$(baseline_get runtime)" "$(jp $CTR/tiny-gpt '{.spec}')"
why "Fix the Experiment, not the runtime."
check "Experiment $E exists" kubectl get $EXP $E
why "kubectl apply -f manifests/experiment.yaml"
kubectl get $EXP $E >/dev/null 2>&1 || exit 1
check_eq "Its Trials are TrainJobs of the runtime tiny-gpt" "TrainJob tiny-gpt" "$(jp $EXP/$E '{.spec.trialTemplate.trialSpec.kind} {.spec.trialTemplate.trialSpec.spec.runtimeRef.name}')"
cn="$(jp $CTR/tiny-gpt '{.spec.template.spec.replicatedJobs[?(@.name=="node")].template.spec.template.spec.containers[0].name}')"
check_eq "primaryContainerName is the runtime's training container ($cn)" "$cn" "$(jp $EXP/$E '{.spec.trialTemplate.primaryContainerName}')"
why "The Trials get no pods: read the events of the Jobs they create. Spec fields cannot be edited: delete the Experiment and apply it again."
check_eq "The Jobs are retained, so that the TrainJobs and pods can be inspected" true "$(jp $EXP/$E '{.spec.trialTemplate.retain}')"
check_ge "Three Trials are allowed" 3 "$(jp $EXP/$E '{.spec.maxTrialCount}')"
fail_fast

if ! wait_exp $E 120; then
  check "The Experiment has finished ($(exp_progress $E); verify again in a few seconds). Do the Trials have pods? kubectl get trainjobs,pods; kubectl get events" false
  exit 1
fi
check_eq "The Experiment succeeded" True "$(exp_cond $E Succeeded)"
trials="$(exp_trials $E)"
check_ge "At least 3 Trials ran" 3 "$(printf '%s\n' "$trials" | grep -c .)"
bad=0; chain=0; sidecar=0; arg=0; miss=0
for t in $trials; do
  [[ "$(trial_state $t)" == Succeeded ]] || bad=$((bad+1))
  [[ "$(jp $TRIAL/$t '{.spec.runSpec.kind}')" == TrainJob ]] || chain=$((chain+1))
  [[ "$(jp $TJ/$t '{.metadata.ownerReferences[?(@.controller==true)].kind}')" == Trial ]] || chain=$((chain+1))
  tj_owns_jobset $t || chain=$((chain+1))
  pod="$(kubectl get pods -l "jobset.sigs.k8s.io/jobset-name=$t" -o jsonpath='{.items[0].metadata.name}' 2>/dev/null)"
  [[ -n "$pod" && "$(jp pod/$pod '{.spec.containers[*].name}')" == *metrics-logger-and-collector* ]] || sidecar=$((sidecar+1))
  [[ -n "$pod" && "$(jp pod/$pod '{.spec.containers[?(@.name=="node")].args[0]}')" == *"--lr $(trial_param $t lr) "* ]] || arg=$((arg+1))
  [[ "$(obs_rows $t val_loss)" -ge 1 ]] || miss=$((miss+1))
done
check_eq "Every Trial succeeded" 0 "$bad"
check_eq "Every Trial owns a TrainJob that owns a JobSet (Katib -> Trainer chain)" 0 "$chain"
why "Trials made by hand do not count: the chain is Experiment -> Trial -> TrainJob -> JobSet -> Job -> pod."
check_eq "Every pod carries Katib's metrics-collector sidecar" 0 "$sidecar"
check_eq "Every pod trained with its Trial's learning rate" 0 "$arg"
check_eq "val_loss was collected for every Trial" 0 "$miss"
