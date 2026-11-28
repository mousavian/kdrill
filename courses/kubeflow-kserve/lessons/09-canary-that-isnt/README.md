# The canary that isn't

## Concept

A **canary** sends a small share of live traffic to a new model version, so you can compare before you commit. KServe
documents it as `spec.predictor.canaryTrafficPercent`: set it together with the new model and "10 percent of the
traffic goes to the new revision, 90 percent to the previous one". That sentence describes **Serverless** mode, where
Knative keeps *revisions* of the service and its router splits traffic between them (`kubectl get isvc` shows the columns
PREV and LATEST, and `status.components.predictor.traffic` lists the split).

In **Standard** mode there are no revisions. The predictor is one Deployment, and a new model is a rolling update of it:
the old pods are replaced. `canaryTrafficPercent` is not rejected, which is the trap: the field validates, the service goes
Ready, and 100 percent of the traffic moves to the new model as soon as its pod is Ready. Nothing in the status says that
the percentage was ignored. (A `kubectl get deploy,rs` before and after shows it: still one Deployment, one live ReplicaSet.)

What Standard mode does support is **running two InferenceServices and routing between them yourself**:

- an **InferenceGraph** (`serving.kserve.io/v1alpha1`): KServe starts a small router Deployment (`kserve/router`) for the
  graph. Its `root` node has a `routerType`: `Sequence` (chain services), `Splitter` (weighted random choice, what a canary
  needs), `Ensemble` (call several, merge the answers) or `Switch` (pick by a condition on the request). Each step names an
  InferenceService by `serviceName` (or a `serviceUrl`) and, for a splitter, a `weight`; the weights add up to 100.
  Clients call the graph's Service (`http://<graph>`), with the same request body as the model.
- or an ingress / Gateway API route with weighted backends, which is what most production setups use for the cluster edge.

The router calls each step at `/v1/models/<serviceName>:predict`, so a model must be served under its InferenceService name
(the runtimes of this course do that with `{{.Name}}`). The split is random per request, so a share measured on 200
requests is near the weight, not equal to it.

## The situation

`iris` serves model v1 (the PVC `models` holds `iris/v1` and `iris/v2`). `manifests/canary-attempt.yaml` is the team's
10 percent canary of model v2, written as the tutorials say. It is not applied yet.

## Your task

1. Apply `manifests/canary-attempt.yaml` and look at what changed: Deployments, ReplicaSets, pods, and which model
   answers `http://iris-predictor/v1/models/iris:predict`.
2. Do a real canary. `iris` must serve v1 again, without `canaryTrafficPercent`; create `iris-v2` for model v2; create
   the InferenceGraph `iris-split` with a Splitter root node, `iris` at 80-90 and `iris-v2` at 10-20 percent (adding up to 100).

`kdrill verify` checks `iris` (v1, no `canaryTrafficPercent`), `iris-v2` (v2), the graph (`root` is a Splitter with those two
steps, weights adding up to 100, v2 between 10 and 20); that the services and the graph are Ready (up to 45 s each);
that `iris` still answers v1 (the border sample `[6.3,2.9,5.0,1.7]` is class 2) and `iris-v2` v2 (class 1); then **it
sends 200 requests through the graph from the client pod** and checks that both versions answered and the v2 share is within
12 points of its weight.

## Useful commands

    kubectl apply -f manifests/canary-attempt.yaml
    kubectl get isvc,deploy,rs
    kubectl get inferencegraphs
    kubectl explain inferencegraph.spec.nodes
    kubectl logs deploy/iris-split
    kubectl exec client -- curl -s -d '{"instances":[[6.3,2.9,5.0,1.7]]}' http://iris-split/

## On a real cluster

With Knative (Serverless mode) `canaryTrafficPercent` works as documented, and rollback is setting it to 0 or
`kubectl rollout`-like promotion by removing it. In Standard mode a Gateway API `HTTPRoute` with two weighted backends,
Argo Rollouts, or Flagger are the usual tools; the InferenceGraph router adds a hop and its own pod. Graphs can also chain
a pre-processor, a model and a post-processor (`Sequence`) or fan out to several models (`Ensemble`).

## Read more

- https://kserve.github.io/website/latest/modelserving/v1beta1/rollout/canary/
- https://kserve.github.io/website/latest/modelserving/inference_graph/
- https://kserve.github.io/website/latest/admin/kubernetes_deployment/
