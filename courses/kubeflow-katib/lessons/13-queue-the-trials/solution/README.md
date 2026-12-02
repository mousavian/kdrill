# Solution

    kubectl delete experiment queued-search
    kubectl apply -f solution/experiment.yaml
    kdrill verify          # about a minute

The only change is the label `kueue.x-k8s.io/queue-name: tuning` in `trialSpec.metadata`.

- Kueue's Job integration acts on a Job with a queue-name label. It suspends the Job, creates a **Workload**
  for it (named `job-<job>-<hash>`, with the Job's total requests: 250m CPU and 450Mi), and admits the Workload when the ClusterQueue has quota
  left. The Job is unsuspended only then; before that it exists but has no pods. Katib sees a running Trial
  whose Job is waiting; it does not know about Kueue and keeps `parallelTrialCount` Trials active. With 700m CPU
  Kueue admits two Trials (three would need 750m), and the other two Jobs stay `Suspended` until one finishes.
- That is the difference between the two knobs: `parallelTrialCount` is what *this Experiment* may ask for;
  the queue is what the *platform* grants, shared by every Experiment and Job that uses the ClusterQueue.
  An Experiment that asks for more than it is granted just waits, instead of overloading the cluster.
- `retain: true` kept the Jobs, so their Workloads (owned by the Jobs) are still there for `kubectl get workloads`
  and for verify, which reads their `Admitted` and `Finished` times.
