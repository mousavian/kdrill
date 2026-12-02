# Early stopping with the median rule

## Concept

Most of the compute in a search goes into runs that never had a chance. **Early stopping** ends a Trial
as soon as its curve shows it is behind. Katib's rule is **medianstop**, a service that runs in the same
Deployment as the Suggestion (a second container, `early-stopping`):

- once `min_trials_required` Trials have *succeeded*, it takes, for each of them, the average of the first
  `start_step` reported values of the objective, and the median of those averages;
- every **new** Trial gets the rule "stop when the objective is worse than that median, from the
  `start_step`-th reported value on" (`spec.earlyStoppingRules`, `-stop-rule` on the sidecar);
- the sidecar checks every value it reads; when the rule holds it kills the training process and the Trial becomes
  `EarlyStopped`. The values reported until then are kept as its observation. It counts as a *finished* Trial,
  not a failed one.

So early stopping needs two things from the Trials: **a curve** (the objective is reported during the run, as in
lesson 4: with only a final value there is nothing to compare), and **time**: the first Trials run without
a rule, because there is no median yet. Median stopping is blunt: it stops what is worse than the typical
earlier Trial, so it is only as good as the Trials it learns from.

In this Katib version there is one more thing, and it is not obvious. The Experiment controller does not
ask for a replacement while an early-stopped Trial has no observation yet, and the observation is
read through the Trial's Job, which Katib deletes as soon as the Trial ends, unless `retain: true`. Without it the
Experiment can stall.

## The situation

`manifests/experiment.yaml` is the Experiment `early-stop`: ten Trials of 200 steps, two at a time, random
search over five learning rates of which four (0.00001 to 0.00008) are far too small to learn anything in that
time and one (0.006) is fine. The training loss is read from the step lines every 10 steps, and the
median-stop rule is configured: it needs two finished Trials and applies from the fourth value. The search
seed is fixed.

## Your task

1. Apply the Experiment and watch it for a minute or two (`kubectl get experiment,trials`). Some Trials
   end `EarlyStopped`. Does the Experiment end?
2. Find out what it is waiting for, fix the Experiment, and run it to the end.

`kdrill verify` checks that the Experiment still uses `medianstop` on `loss` with ten Trials of 200 steps, and that
the Jobs are retained; that it succeeds by running all ten (two to three minutes); that at least one Trial is `EarlyStopped`
and `status.trialsEarlyStopped` agrees; that each early-stopped Trial carries a stop rule, stored four or more but
fewer than all of its loss values, has an observation, had a maximum loss above the rule's median, and never
reached the end of its run; that the other Trials reported every value; and that no Trial failed.

## Useful commands

    kubectl apply -f manifests/experiment.yaml
    kubectl get experiment,trials
    kubectl get trial NAME -o jsonpath='{.spec.earlyStoppingRules}{"\n"}{.status.observation}{"\n"}'
    kubectl get pods
    kubectl logs deploy/early-stop-random -c early-stopping

## On a real cluster

Median stopping is cheap and fits many curves; Hyperband (`hyperband` algorithm) goes further by
giving small budgets to many Trials and more to the survivors, but needs training code that can run for a
given resource budget. Whatever the rule, test it on a curve you understand first: an aggressive rule
discards slow starters (warm-up, a learning-rate schedule) that would have won.

## Read more

- https://www.kubeflow.org/docs/components/katib/user-guides/early-stopping/
- https://www.kubeflow.org/docs/components/katib/user-guides/metrics-collector/
