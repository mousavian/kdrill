# Reading results, resuming and re-running the best

## Concept

When an Experiment ends, its answer is in the object:

- `status.currentOptimalTrial` has the name of the best Trial (`bestTrialName`), its
  `parameterAssignments` (the winning parameter values) and its `observation` (the metrics, each with
  `min`, `max` and `latest`). "Best" means the lowest (or highest, for `maximize`) value of the
  objective metric, by the `min` or `max` of the history (see `objective.metricStrategies`).
- Every Trial keeps its own parameters and observation: `kubectl get trials -o wide`, and the rendered
  trial spec in `spec.runSpec`.
- Katib's database holds all reported values; the Katib UI plots them.

Searches are rarely done in one go: "three more Trials" is a normal request. Katib can **resume** an Experiment
that has ended by reaching `maxTrialCount`: raise the number (the three budget fields are the only editable
ones, and the new `maxTrialCount` must be larger than the number of Trials so far) and the Experiment
goes `Restarting`, then `Running`, and asks its Suggestion for more. That only works if the algorithm's
state is still around, which is what `spec.resumePolicy` decides:

- `Never` (the default): the Suggestion service is deleted when the Experiment ends; no restart.
- `LongRunning`: the Suggestion Deployment and Service stay for as long as the Experiment exists.
- `FromVolume`: the service is deleted but its state is kept on a PersistentVolume and restored on restart.

The policy is part of the immutable spec, so you have to choose it before you know that you need it.

The last step of tuning is not Katib's: the winning values go into one longer, final training run (here
a plain Job; in practice a pipeline or a TrainJob), which is how a search turns into a model.

## The situation

`manifests/experiment.yaml` is the Experiment `tune`: random search over the learning rate (0.002 to 0.01) and the
number of layers (1 to 3), `val_loss`, three Trials of 100 steps. The team wants three more Trials on top of
those, and then a proper training run with the best configuration.

## Your task

1. Run the Experiment and, when it has finished its three Trials, try to raise `maxTrialCount` to 6. Read the answer.
2. Make it possible to extend the search, and extend it, keeping the first three Trials: the Experiment must end
   with six Trials, the first three finished before the other three were created, all served by one Suggestion.
3. When all six are done, create the Job `final-train`: the `train` command of the Trial template (image
   `kdrill.local/ml-tiny:0.1.0`), 400 steps, seed 3, with the learning rate and layer count that are in the
   Experiment's `status.currentOptimalTrial`.

`kdrill verify` checks that `tune` has `resumePolicy: LongRunning` and `maxTrialCount` of at least 6; that it
succeeded with six succeeded Trials, has a `Restarting` condition (it was resumed, not created again), the first three
Trials finished before the fourth was created, and one Suggestion with 6 requests; that the Job `final-train` runs
the tiny image with `train`, `--steps 400`, `--seed 3`, and the Experiment's best `--lr` and `--n-layer`; that it
completes (about 20 seconds); and that its `val_loss` is below the best Trial's.

## Useful commands

    kubectl apply -f manifests/experiment.yaml
    kubectl patch experiment tune --type=merge -p '{"spec":{"maxTrialCount":6}}'
    kubectl get experiment tune -o jsonpath='{.status.currentOptimalTrial}'; echo
    kubectl get trials -o custom-columns=NAME:.metadata.name,LR:.spec.parameterAssignments[0].value,LAYERS:.spec.parameterAssignments[1].value,VAL_LOSS:.status.observation.metrics[0].min
    kubectl get experiment tune -o jsonpath='{.status.conditions[*].type}'; echo

## On a real cluster

`FromVolume` is the policy for long-lived Experiments on clusters where an idle Suggestion pod per Experiment is
too much; it needs a PersistentVolume and is configured per algorithm in the Katib config (the lab leaves
it out). `LongRunning` costs one small Deployment per Experiment and is the simplest choice for
searches that get extended. The Katib SDK's `KatibClient.get_optimal_hyperparameters()` reads
`currentOptimalTrial` for you.

## Read more

- https://www.kubeflow.org/docs/components/katib/user-guides/resume-experiment/
- https://www.kubeflow.org/docs/components/katib/user-guides/hp-tuning/configure-experiment/
