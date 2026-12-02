# Solution

    kubectl label namespace drill katib.kubeflow.org/metrics-collector-injection=enabled
    kubectl apply -f manifests/experiment.yaml
    kdrill verify          # the Experiment takes about a minute

- The first `kubectl apply` was refused by the Katib webhook: *the namespace lacks label
  "katib.kubeflow.org/metrics-collector-injection: enabled"*. The label is the switch for the metrics
  collector: Katib adds a sidecar to every Trial pod in a namespace that has it, and refuses Experiments in
  a namespace that does not, because their Trials could never report a metric.
- After the label, the Experiment creates one **Suggestion** (and a small Deployment, `lr-search-random`,
  that serves the random algorithm), asks it for parameter sets, and creates one **Trial** per set. Each
  Trial renders the trial template with its values and creates a Job. The sidecar reads the training
  output, finds `val_loss=...` and `final_loss=...` and stores them in Katib's database; the Trial's
  `status.observation` is read from there, and the Experiment keeps the best one in
  `status.currentOptimalTrial`.
