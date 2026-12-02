Kueue manages a Job only when it carries the label `kueue.x-k8s.io/queue-name`. The Jobs here are created by Katib from the trial template, so the label has to be in the template: not on the Experiment, and not on the namespace.
---
`spec.trialTemplate.trialSpec` is the manifest of the Job: give it a `metadata.labels` of its own, next to `apiVersion` and `kind`, with `kueue.x-k8s.io/queue-name: tuning`. Katib puts the labels on the Job it creates. Delete the Experiment and apply it again; keep `parallelTrialCount: 4`, the queue is what limits the Trials now.
---
Check it works while it runs: `kubectl get workloads,jobs` shows the Workloads of the Trials that are not admitted yet (Jobs `Suspended`, no pods).
