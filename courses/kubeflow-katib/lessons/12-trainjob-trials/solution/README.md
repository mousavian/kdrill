# Solution

    kubectl delete experiment trainjob-search
    sed 's/primaryContainerName: train/primaryContainerName: node/' manifests/experiment.yaml | kubectl apply -f -
    kdrill verify          # about 45 s

- Katib creates a **TrainJob** per Trial (`TrainJob.v1alpha1.trainer.kubeflow.org` is in the controller's
  `trialResources`, and its RBAC allows it) and watches its status conditions (`Complete`, `Failed`: Katib has
  defaults for TrainJobs). Trainer turns the TrainJob and the runtime `tiny-gpt` into a JobSet, a Job and
  a pod, exactly as in the kubeflow-trainer course; Katib is only the parent: Trial -> TrainJob -> JobSet -> Job -> pod.
- The metrics collector is added to the pod by Katib's **pod webhook**. It must wrap the training container
  of the pod, which it finds by the name in `primaryContainerName`. The pod comes from the *runtime*, whose container is `node`, not `train`.
  With the wrong name the webhook refused every pod (`Unable to find primary container train in mutated pod
  containers`), the Job controller kept retrying (events `FailedCreate` on the Job), and the Trials stayed
  `Running` with no pod and no failure: a stuck Trial, not a failed one.
- Which pod is the primary one matters for distributed Trials: Katib reads metrics from the pod
  labelled `jobset.sigs.k8s.io/replicatedjob-name: node` and `batch.kubernetes.io/job-completion-index: "0"`
  (the defaults for TrainJobs; `primaryPodLabels` changes them), so a 2-node TrainJob reports the metrics of node 0.
- Per-Trial overrides go in the TrainJob's `spec.trainer` (args, env, image, resources, `numNodes`); the runtime
  stays the platform's. `${trialParameters.learningRate}` is replaced in it like in any trial template.
