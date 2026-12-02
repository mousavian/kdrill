# TrainJobs as Trials

## Concept

Katib decides *which* settings to try; it does not care *how* a Trial runs. A trial template can be
any resource kind listed in the controller's `trialResources` (this lab's Katib: `Job` and
`TrainJob`), as long as Katib can tell when it is done. So the two projects compose: Katib owns the
search, **Kubeflow Trainer** owns the training. For each Trial Katib creates a TrainJob that refers to a
(Cluster)TrainingRuntime, and the Trainer controller builds the JobSet, the Job and the pods:

    Experiment -> Trial -> TrainJob -> JobSet -> Job -> pod

Everything you learned about runtimes applies: the platform team owns the runtime (image, launcher,
node count policy), and the Trial only overrides what a user may, in the TrainJob's `spec.trainer` (here the
`args`, with `${trialParameters...}` placeholders). A distributed runtime (`numNodes: 2`) works the same way;
only one pod reports metrics.

Two details connect the projects. **Success and failure**: Katib reads the TrainJob's status conditions
(`Complete`, `Failed`); for TrainJobs it has defaults, so you do not write `successCondition` and
`failureCondition`. **Metrics**: the metrics collector is added by Katib's pod webhook to the pod of a Trial. The
webhook finds the pod to read by labels (for TrainJobs the replicated job `node`, completion index 0; `primaryPodLabels`
changes that) and the container to wrap by `primaryContainerName`, which for a TrainJob is the container
of the *runtime's* replicated job, not something in the TrainJob you wrote.

Katib also needs permission and awareness: the TrainJob kind is in the controller's `trialResources` and its
role may create TrainJobs, and the CRD must exist when the Katib controller starts (this lab installs
Trainer first). In Trainer 2.4 there is also an experimental `OptimizationJob`, a hyperparameter search
built into Trainer; Katib is the established, much richer tool and the one this course teaches.

## The situation

The platform's runtime `tiny-gpt` (one node, the tiny GPT) is installed. `manifests/experiment.yaml` is the
Experiment `trainjob-search`: random search over the learning rate (0.002 to 0.01), three Trials, each a
TrainJob of `tiny-gpt` with `--steps 100` and the learning rate as `args`. The Jobs are retained. Apply it
and see what the Trials do.

## Your task

1. Apply the Experiment. The Trials say Running, but nothing runs. Follow the chain of objects down
   from a Trial and find the error.
2. Fix the Experiment and run it to the end.

`kdrill verify` checks that the runtime is untouched; that the Experiment's Trials are TrainJobs of `tiny-gpt`, that
`primaryContainerName` is the runtime's training container, and that the Jobs are retained; that it
succeeds (about 45 seconds); and for each Trial that it succeeded, that it owns a TrainJob which owns a
JobSet (so nothing was made by hand), that its pod has Katib's sidecar and trained with the Trial's
learning rate, and that `val_loss` reached Katib's database.

## Useful commands

    kubectl apply -f manifests/experiment.yaml
    kubectl get trials,trainjobs,jobsets,jobs,pods
    kubectl get events --sort-by=.lastTimestamp | tail -5
    kubectl get clustertrainingruntime tiny-gpt -o yaml
    kubectl get trial NAME -o jsonpath='{.metadata.ownerReferences[0].kind} {.spec.runSpec.kind}'; echo

## On a real cluster

This is the usual shape of a platform: Trainer runtimes for PyTorch, JAX or MPI jobs with the right images
and gang scheduling, and Katib Experiments on top of them. Keep Trials small enough to queue (the next
lesson), and remember that a multi-node Trial multiplies the cost of every Trial.

## Read more

- https://www.kubeflow.org/docs/components/katib/user-guides/hp-tuning/configure-experiment/
- https://www.kubeflow.org/docs/components/trainer/overview/
- https://www.kubeflow.org/docs/components/katib/user-guides/trial-template/
