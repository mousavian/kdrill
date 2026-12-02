Apply the Experiment and read the answer. The webhook compares three lists: the parameters, the trialParameters (name and reference) and the placeholders in the template.

    kubectl apply -f manifests/experiment.yaml
    kubectl get configmap tiny-trial -o jsonpath='{.data.trial\.yaml}'
---
Every `reference` must be the exact name of a parameter in `spec.parameters`, and every trialParameter `name` is the word used in `${trialParameters.NAME}` in the template. `n-layer` is not `n_layer`. An Experiment's spec cannot be edited (only the budgets can): delete it and apply it again.
---
Once it is accepted, look at the Trials' arguments: `kubectl get trials -o jsonpath='{range .items[*]}{.spec.runSpec.spec.template.spec.containers[0].args}{"\n"}{end}'`. A Trial that fails: `kubectl describe trial NAME` and the pod log. The training script takes `--n-layer` as an integer; Katib prints a `double` parameter like 2.3917.
