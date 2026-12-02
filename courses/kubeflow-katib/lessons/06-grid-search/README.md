# Grid search

## Concept

The **algorithm** decides which parameter sets the Experiment tries next. Katib ships several, each in
the image of a Suggestion service. The simplest to reason about is **grid**: pick a finite list of values for
every parameter and try every combination once. It is exhaustive, so the result is easy to explain and
nothing is missed, but the number of Trials is the *product* of the number of values of each parameter: three
parameters with ten values each is a thousand Trials.

A grid needs finite spaces. A `double` parameter needs a `step`: `min: 0.002, max: 0.008, step: 0.003` is the
three values 0.002, 0.005, 0.008. An `int` steps by one; `discrete` and `categorical` parameters
list their values. The Suggestion service checks the Experiment when it starts and reports problems on the
**Suggestion** object (`kubectl describe suggestion NAME`): when its validation fails, the Suggestion and
then the Experiment end `Failed`, usually within seconds, with the reason in the message. For a grid it
refuses a `double` without `step`, and a `maxTrialCount` larger than the number of combinations.

The grid algorithm is built on Optuna's grid sampler; it hands out the points in random order, so an Experiment
that is stopped early still covers the space broadly. Random search (`random`, lesson 7) is the other simple
baseline; it scales to many parameters but may repeat or miss points.

## The situation

`manifests/experiment.yaml` is the Experiment `grid-search`: grid algorithm, minimize `val_loss`, the learning
rate between 0.002 and 0.008 and the number of layers between 1 and 3, `maxTrialCount: 8`, three Trials at
a time. It is meant to compare **exactly six** configurations: the learning rates 0.002, 0.005 and
0.008 with one and with two layers.

## Your task

1. Apply the Experiment and see how long it lives. Find the reason on the Suggestion.
2. Fix the search space and the budget so that the Experiment evaluates exactly the six configurations, each
   once.
3. Delete the Experiment, apply the new version, let it succeed, and look at which Trial won.

`kdrill verify` checks that the Experiment uses the grid algorithm, minimizing `val_loss`, with
`maxTrialCount: 6`; that it succeeds (about 45 seconds); that exactly six Trials ran and all succeeded; that
together they cover every combination of the three learning rates and the two layer counts exactly once;
that every Job got its Trial's layer count; and that `status.currentOptimalTrial` is the Trial with the lowest
`val_loss`.

## Useful commands

    kubectl apply -f manifests/experiment.yaml
    kubectl get experiment,suggestion
    kubectl describe suggestion grid-search | tail -15
    kubectl get trials -o custom-columns=NAME:.metadata.name,LR:.spec.parameterAssignments[0].value,LAYERS:.spec.parameterAssignments[1].value,VAL_LOSS:.status.observation.metrics[0].min

## On a real cluster

Grid search is mostly used for very small spaces and for ablations ("what does one more layer buy us at
exactly these learning rates?"). For larger spaces teams switch to random, Bayesian or evolutionary
algorithms (next lessons), because a grid spends most of its Trials on parameters that do not matter.

## Read more

- https://www.kubeflow.org/docs/components/katib/user-guides/hp-tuning/configure-algorithm/
- https://optuna.readthedocs.io/en/stable/reference/samplers/generated/optuna.samplers.GridSampler.html
