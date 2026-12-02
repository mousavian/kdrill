source "$KDRILL_HOME/courses/kubeflow-katib/lib.sh"
E=queued-search
CQ=clusterqueue.kueue.x-k8s.io/tuning-cq

check_eq "The ClusterQueue tuning-cq is unchanged" "$(baseline_get quota)" "$(jp $CQ '{.spec.resourceGroups}')"
why "Use the queue as it is: its quota is the platform's decision."
check "Experiment $E exists" kubectl get $EXP $E
why "kubectl apply -f manifests/experiment.yaml"
kubectl get $EXP $E >/dev/null 2>&1 || exit 1
check_eq "The Experiment still asks Katib for four parallel Trials (the queue limits them)" 4 "$(jp $EXP/$E '{.spec.parallelTrialCount}')"
check_eq "The Trials' Jobs are submitted to the queue tuning (label kueue.x-k8s.io/queue-name in the trial template)" tuning \
  "$(jp $EXP/$E '{.spec.trialTemplate.trialSpec.metadata.labels.kueue\.x-k8s\.io/queue-name}')"
why "Kueue only manages a Job that carries the label, and these Jobs are made by Katib from the trial template. Spec fields cannot be edited: delete the Experiment and apply it again."
check_eq "The Jobs are retained (their Workloads stay for inspection)" true "$(jp $EXP/$E '{.spec.trialTemplate.retain}')"
check_ge "Six Trials are allowed" 6 "$(jp $EXP/$E '{.spec.maxTrialCount}')"
fail_fast

if ! wait_exp $E 140; then
  check "The Experiment has finished ($(exp_progress $E); verify again in a few seconds, it takes about a minute)" false
  exit 1
fi
check_eq "The Experiment succeeded" True "$(exp_cond $E Succeeded)"
trials="$(exp_trials $E)"
check_ge "At least 6 Trials ran" 6 "$(printf '%s\n' "$trials" | grep -c .)"
bad=0; nowl=0; notadm=0; events=""
for t in $trials; do
  [[ "$(trial_state $t)" == Succeeded ]] || bad=$((bad+1))
  w="$(wl_of Job $t)"
  if [[ -z "$w" ]]; then nowl=$((nowl+1)); continue; fi
  [[ "$(wl_cond $w Admitted)" == True ]] || notadm=$((notadm+1))
  events="$events
$(wl_time $w Admitted) S
$(wl_time $w Finished) E"
done
check_eq "Every Trial succeeded" 0 "$bad"
check_eq "Every Trial's Job has a Kueue Workload" 0 "$nowl"
why "No Workload: the Job was not in the queue."
check_eq "Every Workload was admitted" 0 "$notadm"
fail_fast
maxrun="$(printf '%s\n' "$events" | grep -E ' [SE]$' | sort -k1,1 -k2,2 | awk '$2=="S"{r++; if(r>m)m=r} $2=="E"{r--} END{print m+0}')"
check "Kueue never had more than two Trials admitted at once (at most $maxrun were)" bash -c '(( $1 <= 2 ))' _ "$maxrun"
why "The quota allows 700m CPU; a Trial asks for 250m."
check "... and it did run two side by side (at most $maxrun)" bash -c '(( $1 == 2 ))' _ "$maxrun"
miss=0; for t in $trials; do [[ "$(obs_rows $t val_loss)" -ge 1 ]] || miss=$((miss+1)); done
check_eq "val_loss was collected for every Trial" 0 "$miss"
