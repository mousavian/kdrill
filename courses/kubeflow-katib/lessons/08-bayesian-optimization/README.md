# Bayesian optimization and the Suggestion service

## Concept

Random search ignores results. **Bayesian optimization** uses them: it fits a *surrogate model* (a Gaussian
process by default) to the (parameters, objective) pairs seen so far, and chooses the next point where the model
expects either a good value or a lot to learn (the *acquisition function*). It needs far fewer Trials than a
grid or random search when each Trial is expensive. Katib's `bayesianoptimization` runs the scikit-optimize
library (skopt) in the `suggestion-skopt` image.

It is configured through `algorithmSettings`, validated by the service itself (so mistakes show up on the
**Suggestion**, not at admission):

- `base_estimator`: the surrogate, one of `GP`, `RF`, `ET`, `GBRT`;
- `n_initial_points`: how many points to draw at random before the first model is fitted, **default 10**;
- `acq_func` (`gp_hedge`, `LCB`, `EI`, `PI`, ...), `acq_optimizer` and `random_state`.

Because the model is fitted from *finished* Trials, `n_initial_points` must fit your budget: if it is as large as
`maxTrialCount`, the "Bayesian" search is random. And it gains from feedback, so a high `parallelTrialCount` helps less than
for random search: several points are chosen before earlier ones report.

Every Experiment has one **Suggestion** and one Suggestion service: a Deployment named `<experiment>-<algorithm>`,
running the algorithm's image. The Experiment controller asks it for N parameter sets (the Suggestion's
`spec.requests`), the service answers, and the answers are listed in `status.suggestions`. With the default
`resumePolicy: Never` the Deployment is deleted when the Experiment ends; `LongRunning` keeps it, which allows
extending the Experiment later (lesson 11) and lets you read its log.

## The situation

`manifests/experiment.yaml` is the Experiment `bayes`: Bayesian optimization of the learning rate (0.0001 to
0.03) and the layer count (1 to 3), `val_loss`, eight Trials, two at a time. It will not start properly.

## Your task

1. Apply it and find out, from the Suggestion, why it fails.
2. Make the search Bayesian in more than name: the surrogate model must choose at least four of the eight
   Trials.
3. Keep the Suggestion service after the Experiment finishes, run it to the end, and read the service's log.

`kdrill verify` checks that the Experiment uses `bayesianoptimization` with a budget of 8, a `base_estimator`
the service supports, an `n_initial_points` between 1 and 4, and `resumePolicy: LongRunning`; that it
succeeds (about a minute and a half); that eight Trials ran, all succeeded, no parameter set twice; that the
Suggestion Deployment is still there, runs the skopt image and logged at least four `New suggested parameters` lines; and that
the Suggestion lists the same eight.

## Useful commands

    kubectl apply -f manifests/experiment.yaml
    kubectl describe suggestion bayes | tail -12
    kubectl get deploy,pods
    kubectl logs deploy/bayes-bayesianoptimization -c suggestion
    kubectl get suggestion bayes -o jsonpath='{.status.suggestions[*].parameterAssignments}'; echo

## On a real cluster

Bayesian optimization pays off when a Trial costs minutes to hours, the space is continuous and
smooth, and there are few parameters. For categorical-heavy or high-dimensional spaces, TPE (`tpe`,
`multivariate-tpe`) or CMA-ES (`cmaes`) are usual choices; Katib also has `sobol` (quasi-random),
`hyperband` (with early resource allocation) and `pbt` (population based training).

## Read more

- https://www.kubeflow.org/docs/components/katib/user-guides/hp-tuning/configure-algorithm/
- https://scikit-optimize.github.io/stable/modules/generated/skopt.Optimizer.html
