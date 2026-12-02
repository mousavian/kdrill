Run the Experiment, and when it has finished try to give it more Trials:

    kubectl apply -f manifests/experiment.yaml
    kubectl patch experiment tune --type=merge -p '{"spec":{"maxTrialCount":6}}'

Read the answer.
---
Only experiments whose Suggestion service survives their end can be restarted: `spec.resumePolicy` must be `LongRunning` (the Suggestion Deployment keeps running) or `FromVolume` (its state is kept on a volume). The default is `Never`, and the policy cannot be changed afterwards: delete the Experiment and apply it again with `resumePolicy: LongRunning`, let it finish its three Trials, then raise `maxTrialCount` to 6 with the patch.
---
The best configuration is in the Experiment's status once all six Trials are done:

    kubectl get experiment tune -o jsonpath='{.status.currentOptimalTrial.parameterAssignments}'; echo

Write a Job `final-train` from the `train` command with those values: `--lr`, `--n-layer`, `--steps 400`, `--seed 3` (copy the container from the Experiment's trial template; image kdrill.local/ml-tiny:0.1.0).
