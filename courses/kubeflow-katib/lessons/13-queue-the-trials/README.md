# Kueue quota around Trials

## Concept

`parallelTrialCount` tells Katib how many Trials it may keep active. It is a promise by the *author of the
Experiment*. On a shared cluster that is not enough: ten people each running an Experiment with four parallel
Trials can ask for far more than the cluster has, and the pods that do not fit just sit `Pending`, or worse, take
the nodes of somebody else's training.

**Kueue** (the queueing system of the earlier courses) puts the decision with the platform. A Job that carries
the label `kueue.x-k8s.io/queue-name: <LocalQueue>` is *suspended* when created; Kueue makes a **Workload**
for it with the Job's total requests, and admits the Workload when the ClusterQueue behind the LocalQueue
has quota left. Only then is the Job unsuspended and its pod created. Everything else waits in the queue,
fairly, whoever submitted it.

Katib needs no special support for this, only the label on the Job it creates. It goes in the trial template,
in the `metadata` of the `trialSpec` (the template of the Job, not the Experiment's own metadata). Katib
copies those labels to the Job. From Katib's side nothing changes: it sees Trials that are `Running`, but some
of their Jobs are waiting in the queue, and those Trials start later. So the real parallelism is the *smaller* of
`parallelTrialCount` and what the queue grants. (A TrainJob works the same way, as the kubeflow-trainer course
showed: the label goes on the TrainJob.)

Some care with the numbers: Kueue counts the requests of the Job's own pod template; the metrics-collector
sidecar Katib adds later does not take part in admission.

## The situation

`manifests/queues.yaml` (already applied) is the platform's queue: LocalQueue `tuning` in this namespace,
backed by ClusterQueue `tuning-cq` with 700m CPU and 2Gi of memory, room for two Trials of 250m CPU and 450Mi.
`manifests/experiment.yaml` is the Experiment `queued-search`: six Trials of 100 steps, `parallelTrialCount: 4`,
Jobs retained. It does not use the queue, so four Trials run at once.

## Your task

Submit the Trials through the queue `tuning`, keeping `parallelTrialCount: 4` and the six Trials, so that Kueue
admits two at a time. The queue and the Experiment's other fields stay as they are.

`kdrill verify` checks that the ClusterQueue is unchanged, that the Experiment still has `parallelTrialCount: 4`,
six Trials, retained Jobs and the queue-name label in its trial template; that it succeeds (about a minute);
that every Trial succeeded, has a Job with a Kueue Workload, and that every Workload was admitted; that,
from the `Admitted` and `Finished` times of the Workloads, never more than two (and at one time exactly
two) were admitted together; and that `val_loss` was collected for every Trial.

## Useful commands

    kubectl apply -f manifests/experiment.yaml
    kubectl get localqueue,clusterqueue
    kubectl get workloads,jobs,trials
    kubectl get pods
    kubectl describe workload NAME | tail -15

## On a real cluster

Teams give each tenant a LocalQueue and share the quota between ClusterQueues in a cohort, with priorities and
preemption (see the training-platform and gpu-scheduling courses). For multi-GPU Trials the same label on a
TrainJob gives gang admission: all the nodes of a Trial or none. Long Experiments that must not block shorter
ones are a job for Kueue's priorities, not for `parallelTrialCount`.

## Read more

- https://kueue.sigs.k8s.io/docs/overview/
- https://kueue.sigs.k8s.io/docs/tasks/run/jobs/
- https://www.kubeflow.org/docs/components/katib/user-guides/hp-tuning/configure-experiment/
