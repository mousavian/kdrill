# Your first Experiment

## Concept

Tuning a model means training it many times with different settings (hyperparameters) and keeping the best
run. **Katib**, the Kubeflow project for this, turns that loop into three custom resources:

- an **Experiment** is the whole search: the *objective* (a metric to minimize or maximize), the *search
  space* (parameters and their ranges), the *algorithm* (random, grid, Bayesian, ...), a budget (how many
  Trials in total, how many at once) and a *trial template*;
- a **Suggestion** is Katib's conversation with the algorithm. It lives in its own small Deployment (one per
  Experiment, using the image of the chosen algorithm) and answers "give me N parameter sets";
- a **Trial** is one try: one parameter set, one rendered copy of the trial template (here a Job), the
  metrics that run reported, and a verdict.

The Experiment controller keeps `parallelTrialCount` Trials active until `maxTrialCount` is reached, asking
the Suggestion for new parameter sets as it goes. Each Trial creates its Job, and the Trial controller
watches it. Metrics reach Katib through a **metrics-collector sidecar** that Katib injects into the Trial's
pod: by default it reads the primary container's output for `name=value` pairs and stores them in Katib's
database (PostgreSQL in this lab; the controller and a DB manager sit in the `kubeflow` namespace). The
Experiment keeps the best Trial in `status.currentOptimalTrial`.

Katib only injects the sidecar into namespaces labelled `katib.kubeflow.org/metrics-collector-injection:
enabled`, and its admission webhook refuses Experiments in other namespaces.

## The situation

`manifests/experiment.yaml` is the Experiment `lr-search`: random search over the learning rate (0.0005 to
0.01) of the tiny character-level GPT, objective `val_loss`, four Trials of 100 training steps, two at a
time. The training run prints `final_loss=...` and `val_loss=...` when it finishes. Nothing runs yet, and this
namespace is new.

## Your task

1. Apply `manifests/experiment.yaml` and read the answer.
2. Make the Experiment run to the end.
3. Look at what it created: the Suggestion and its Deployment, the Trials, their Jobs and pods.

`kdrill verify` checks that the namespace is labelled; that Experiment `lr-search` keeps its objective
(minimize `val_loss`) and its budget of at least 4 Trials; that it succeeded by reaching the maximum number
of Trials (about a minute); that each Trial is owned by the Experiment, succeeded, and tried a different
learning rate inside the search space; that the metrics collector stored `val_loss` for every Trial in
Katib's database (so Trials made by hand, or Jobs without Trials, do not count); and that the
Experiment's optimal Trial is the one with the lowest `val_loss`.

## Useful commands

    kubectl apply -f manifests/experiment.yaml
    kubectl get experiment,suggestion,trial,jobs,pods
    kubectl get trials -o custom-columns=NAME:.metadata.name,LR:.spec.parameterAssignments[0].value,STATE:.status.conditions[-1:].type,VAL_LOSS:.status.observation.metrics[0].min
    kubectl describe experiment lr-search
    kubectl get experiment lr-search -o jsonpath='{.status.currentOptimalTrial}'; echo

## Compared with the Indexed-Job sweep

The training-platform course ran a sweep as one Indexed Job (lesson 10): three fixed learning rates, one
pod per index, and you read the results from files and picked the winner yourself. Katib adds what that
lacks: a search space instead of a list, algorithms that choose the next values from earlier results,
a budget with failure limits, metrics collected into a database and compared for you, early stopping, and
a record of every Trial as an object. The price is a controller, a database and a Suggestion service. For three
fixed values an Indexed Job is enough; for tens of runs with a real search it is not.

## On a real cluster

Katib is usually installed with the rest of Kubeflow, often with MySQL, and the labelled namespaces are
the user profiles. The Python SDK (`KatibClient.tune(...)`) creates the same Experiment from a training
function. A Trial normally trains for minutes or hours on GPUs; here it takes seconds, but the objects and
the flow are the same.

## Read more

- https://www.kubeflow.org/docs/components/katib/overview/
- https://www.kubeflow.org/docs/components/katib/user-guides/hp-tuning/configure-experiment/
- https://www.kubeflow.org/docs/components/katib/reference/architecture/
