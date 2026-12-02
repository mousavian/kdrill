source "$KDRILL_HOME/courses/kubeflow-katib/lib.sh"
E=bayes

check "Experiment $E exists" kubectl get $EXP $E
why "kubectl apply -f manifests/experiment.yaml, and read the Suggestion if it fails"
kubectl get $EXP $E >/dev/null 2>&1 || exit 1
check_eq "It uses Bayesian optimization on a budget of 8 Trials" "bayesianoptimization 8" "$(jp $EXP/$E '{.spec.algorithm.algorithmName} {.spec.maxTrialCount}')"
est="$(jp $EXP/$E '{.spec.algorithm.algorithmSettings[?(@.name=="base_estimator")].value}')"
check "base_estimator is one of GP, RF, ET, GBRT (it is ${est:-the default})" bash -c '[[ -z "$1" || "$1" =~ ^(GP|RF|ET|GBRT)$ ]]' _ "$est"
why "The Suggestion service validates its settings; kubectl describe suggestion $E says what it dislikes."
ni="$(jp $EXP/$E '{.spec.algorithm.algorithmSettings[?(@.name=="n_initial_points")].value}')"
check "n_initial_points is set and at most half the budget, so that the model chooses at least 4 Trials (it is ${ni:-the default, 10})" \
  bash -c '[[ "$1" =~ ^[0-9]+$ ]] && (( $1 >= 1 && $1 <= 4 ))' _ "$ni"
why "The default is 10: with 8 Trials every Trial would be a random draw."
check_eq "resumePolicy is LongRunning (the Suggestion service stays for you to read)" LongRunning "$(jp $EXP/$E '{.spec.resumePolicy}')"
fail_fast

if ! wait_exp $E 150; then
  check "The Experiment has finished ($(exp_progress $E); verify again in a few seconds, it takes about a minute and a half)" false
  exit 1
fi
check_eq "The Experiment succeeded" True "$(exp_cond $E Succeeded)"
why "kubectl describe suggestion $E | tail -12; kubectl get trials"
trials="$(exp_trials $E)"
check_eq "Eight Trials ran" 8 "$(printf '%s\n' "$trials" | grep -c .)"
bad=0; lrs=""
for t in $trials; do
  [[ "$(trial_state $t)" == Succeeded ]] || bad=$((bad+1))
  lrs="$lrs $(trial_param $t lr)/$(trial_param $t n_layer)"
done
check_eq "Every Trial succeeded" 0 "$bad"
check_ge "At least 5 different parameter sets were tried (a model may propose the same point again while Trials are still running)" 5 "$(printf '%s\n' $lrs | sort -u | grep -c .)"
img="$(jp deployment/$E-bayesianoptimization '{.spec.template.spec.containers[*].image}')"
check "The Suggestion service is still there and runs the skopt image ($(echo "$img" | sed 's|.*/||; s|@.*||'))" bash -c '[[ "$1" == *suggestion-skopt* ]]' _ "$img"
why "kubectl get deploy; with resumePolicy LongRunning the Deployment $E-bayesianoptimization stays after the Experiment ends."
asks="$(kubectl logs deploy/$E-bayesianoptimization -c suggestion 2>/dev/null | grep -c 'New suggested parameters for Trial')"
check_ge "Its log shows at least 4 \"New suggested parameters\" lines (kubectl logs deploy/$E-bayesianoptimization -c suggestion)" 4 "$asks"
check_eq "The Suggestion records the same 8 parameter sets" 8 "$(jp $SUG/$E '{.status.suggestionCount}')"
