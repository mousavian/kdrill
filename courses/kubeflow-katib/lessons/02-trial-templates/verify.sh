source "$KDRILL_HOME/courses/kubeflow-katib/lib.sh"
E=tune-model

check_eq "The platform's template (ConfigMap tiny-trial) is unchanged" "$(baseline_get template)" "$(jp configmap/tiny-trial '{.data}')"
why "Fix the Experiment, not the template: the platform team owns the template."
check "Experiment $E exists" kubectl get $EXP $E
why "kubectl apply -f manifests/experiment.yaml (read what the webhook says), then fix it"
kubectl get $EXP $E >/dev/null 2>&1 || exit 1
check_eq "The Experiment reads its trial template from the ConfigMap (no inline trialSpec)" "tiny-trial " \
  "$(jp $EXP/$E '{.spec.trialTemplate.configMap.configMapName} {.spec.trialTemplate.trialSpec.kind}')"
check_eq "Parameter types: lr is double, n_layer is int, batch_size is categorical or discrete" "double int" \
  "$(jp $EXP/$E '{.spec.parameters[?(@.name=="lr")].parameterType} {.spec.parameters[?(@.name=="n_layer")].parameterType}')"
why "A layer count must be an integer: Katib produces what the parameterType says. Spec fields cannot be edited: delete the Experiment and apply it again."
bt="$(jp $EXP/$E '{.spec.parameters[?(@.name=="batch_size")].parameterType}')"
check "batch_size is categorical or discrete (it is $bt)" bash -c '[[ "$1" == categorical || "$1" == discrete ]]' _ "$bt"
check_ge "It runs at least 6 Trials (spec.maxTrialCount)" 6 "$(jp $EXP/$E '{.spec.maxTrialCount}')"

if ! wait_exp $E 120; then
  check "The Experiment has finished ($(exp_progress $E); verify again in a few seconds, it takes about a minute)" false
  exit 1
fi
check_eq "The Experiment succeeded" True "$(exp_cond $E Succeeded)"
why "kubectl get trials; a failed Trial: kubectl describe trial NAME, and look at the arguments it was given."
trials="$(exp_trials $E)"
n=$(printf '%s\n' "$trials" | grep -c .)
check_ge "At least 6 Trials ran" 6 "$n"
bad=0; badargs=0; ints=0
for t in $trials; do
  [[ "$(trial_state $t)" == Succeeded ]] || bad=$((bad+1))
  a="$(trial_args $t)"
  [[ "$a" == *'${'* ]] && badargs=$((badargs+1))
  [[ "$(trial_arg $t --lr)" == "$(trial_param $t lr)" ]] || badargs=$((badargs+1))
  [[ "$(trial_arg $t --n-layer)" == "$(trial_param $t n_layer)" ]] || badargs=$((badargs+1))
  [[ "$(trial_arg $t --batch-size)" == "$(trial_param $t batch_size)" ]] || badargs=$((badargs+1))
  [[ "$(trial_arg $t --run-name)" == "$t" ]] || badargs=$((badargs+1))
  [[ "$(trial_param $t n_layer)" =~ ^[1-3]$ ]] || ints=$((ints+1))
  [[ "$(trial_param $t batch_size)" =~ ^(16|32)$ ]] || ints=$((ints+1))
done
check_eq "Every Trial succeeded" 0 "$bad"
check_eq "Every Trial's command carries its own lr, n_layer and batch_size, and its Trial name as --run-name (no \${...} left)" 0 "$badargs"
why "kubectl get trial NAME -o jsonpath='{.spec.runSpec.spec.template.spec.containers[0].args}'"
check_eq "The layer counts are integers from 1 to 3 and the batch sizes 16 or 32" 0 "$ints"
check "Trials were created by the Experiment" bash -c 'for t in $2; do [[ "$(kubectl get trial.kubeflow.org $t -o jsonpath="{.metadata.ownerReferences[0].name}")" == "$1" ]] || exit 1; done' _ $E "$trials"
miss=0; for t in $trials; do [[ "$(obs_rows $t val_loss)" -ge 1 ]] || miss=$((miss+1)); done
check_eq "val_loss was collected for every Trial" 0 "$miss"
