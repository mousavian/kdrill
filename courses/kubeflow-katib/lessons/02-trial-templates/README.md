# Trial templates and parameter types

## Concept

The **trial template** is the part of an Experiment that says *what one Trial runs*. It is any manifest
Katib may create: a Job here, a TrainJob in lesson 12 (PyTorchJob, TFJob and others on clusters that run the
Training Operator). It is written once, with placeholders, and rendered for each Trial.

Three lists have to line up:

1. `spec.parameters`: the search space. Each has a `name`, a `parameterType` and a `feasibleSpace`:
   `double` and `int` take `min`, `max` and optionally `step`; `discrete` takes a list of numbers;
   `categorical` a list of strings.
2. `trialTemplate.trialParameters`: the wiring. Each entry has a `name` and a `reference`, the name of a
   parameter in the search space (or a *meta* reference such as `${trialSpec.Name}`, the Trial's own name,
   or `${trialSpec.Labels[key]}`).
3. The placeholders `${trialParameters.NAME}` in the template, one for each trialParameter `name`.

The Katib webhook checks that all three agree and refuses the Experiment otherwise. What it cannot check
is that the values *make sense for your program*: the type of a parameter decides what Katib produces, and a
value always arrives as text. The template can be written inline (`trialSpec`) or kept in a ConfigMap
(`configMap`: name, namespace and the key `templatePath`), which lets a platform team own the template while
users own the search. An Experiment's spec is immutable apart from its three budgets
(`parallelTrialCount`, `maxTrialCount`, `maxFailedTrialCount`): to change anything else, delete it and apply
it again. For a ConfigMap template Katib also needs the `successCondition` and `failureCondition` (gjson
paths into the created object's status; for an inline Job they default to `Complete` and `Failed`). Each Trial keeps the rendered manifest in `spec.runSpec`, even after its Job is deleted.

## The situation

The ConfigMap `tiny-trial` holds the platform's template: a Job that runs the tiny GPT with
`--lr`, `--n-layer`, `--batch-size` and `--run-name` placeholders. `manifests/experiment.yaml` is the
Experiment `tune-model` that should search the learning rate (0.001-0.01), the number of layers (1-3) and
the batch size (16 or 32) with it, six Trials, three at a time. It has two mistakes.

## Your task

Fix the Experiment and run it to the end. Keep the parameter names `lr`, `n_layer` and `batch_size`, and the
platform's ConfigMap as it is.

`kdrill verify` checks that the ConfigMap is untouched and the Experiment uses it (no inline `trialSpec`);
that `lr` is a double, `n_layer` an int and `batch_size` categorical or discrete; that the Experiment
allows 6 Trials and succeeds (about a minute); and, for every Trial, that it succeeded, that its Job's command
carries exactly the values Katib assigned (`--lr`, `--n-layer`, `--batch-size`) and its own Trial name as
`--run-name`, with no placeholder left over; that layer counts are integers from 1 to 3; and that
`val_loss` was collected for every Trial.

## Useful commands

    kubectl apply -f manifests/experiment.yaml
    kubectl get configmap tiny-trial -o jsonpath='{.data.trial\.yaml}'
    kubectl delete experiment tune-model
    kubectl get trials -o jsonpath='{range .items[*]}{.metadata.name}{": "}{.spec.parameterAssignments}{"\n"}{end}'
    kubectl get trial NAME -o jsonpath='{.spec.runSpec.spec.template.spec.containers[0].args}'; echo
    kubectl describe trial NAME

## On a real cluster

The default trial templates of a Katib install live in a ConfigMap `trial-templates` in the `kubeflow`
namespace; a team's own templates are usually kept next to their Experiments. The Python SDK builds the
template from a training function, and the UI can show the rendered template of every Trial.

## Read more

- https://www.kubeflow.org/docs/components/katib/user-guides/hp-tuning/configure-experiment/
- https://www.kubeflow.org/docs/components/katib/user-guides/trial-template/
