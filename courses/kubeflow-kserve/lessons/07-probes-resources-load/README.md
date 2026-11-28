# Probes, resources and model load time

## Concept

A model server is a pod with two unusual traits: it can need a lot of **memory** (the weights are resident for as long as it
runs) and it takes a while to **load** them. KServe does not know either. Both are yours to declare, in the runtime
(for every service that uses it) or on the InferenceService's `model`/container (for one service; it overrides the runtime).

**Resources.** `requests` are what the scheduler reserves; `limits.memory` is a hard ceiling: a container above it is
killed by the kernel (`OOMKilled`, exit code 137) and restarted, and a model that needs more than the limit crash-loops
forever, always at the same point. Requests too low pack too many pods on a node; limits far above the need waste
reservations nobody can use. When a service sets no resources, KServe applies the defaults of its
`inferenceservice-config` ConfigMap (the lab keeps them small: 50m/96Mi requests, 500m/256Mi limits; a stock install uses 1 CPU / 2 Gi).

**Readiness.** KServe's default readiness probe is a **TCP check on the container port**. It succeeds the moment the server
listens, which for most model servers is *before the model is loaded*. A pod that is "Ready" but answers 503 gets traffic
during every rollout and every scale-up. Make the probe ask the server: v1 has `GET /v1/models/<name>` (200 when loaded),
v2 has `/v2/models/<name>/ready` and `/v2/health/ready`. Because a Deployment's rolling update only removes an old pod once
the new one is Ready, a correct probe is what makes updates seamless. For a load time of minutes add a
`startupProbe`, which also protects the model from the liveness probe (KServe sets none).

In Standard mode the rollout is the Deployment's default `RollingUpdate` (25% surge, 25% unavailable, which for one
replica means one extra pod and none unavailable): the old pod keeps serving until the new one reports ready.

## The situation

The tiny server in this lesson pretends to be a big model: it allocates 300 MB and takes 15 s to load
(`LOAD_MEMORY_MB`, `LOAD_DELAY` in `manifests/runtime.yaml`). The runtime `tiny` has a 192 Mi memory limit and no probes,
and the service `iris` uses it.

## Your task

1. Find out why the pod keeps restarting and give the model the memory it needs (limit no more than twice what it uses).
2. Make KServe send traffic to a pod only when the model is loaded.
3. Prove it with a rollout.

`kdrill verify` checks the effective container of `deploy/iris-predictor`: a memory limit between 400 and 640 Mi, a
request of at least 300 Mi (and not above the limit), and an HTTP readiness probe on `/v1/models/iris`,
`/v2/models/iris/ready` or `/v2/health/ready`; that `iris` is Ready (up to 70 s) and the pod was not OOM-killed; and
then **it rolls the service** (annotation `kdrill.dev/rollout` on the predictor) while the client pod sends about five
requests a second: the rollout must finish within 90 s and **not one of at least 50 requests may fail**. This verify takes
about a minute when everything is right.

## Useful commands

    kubectl get pods
    kubectl describe pod -l serving.kserve.io/inferenceservice=iris | grep -i -A6 "last state"
    kubectl get deploy iris-predictor -o jsonpath='{.spec.template.spec.containers[0].readinessProbe}{"\n"}'
    kubectl top pod
    kubectl exec client -- curl -si http://iris-predictor/v1/models/iris
    kubectl explain inferenceservice.spec.predictor.model.readinessProbe

## On a real cluster

Size memory from a measured peak (including the framework's overhead, not only the weights), and set GPU
requests/limits equal. Model-ready endpoints are how load balancers and gateways decide to send traffic, so they
matter beyond the probe. Add a `PodDisruptionBudget` for services that must survive node drains, and set
`terminationGracePeriodSeconds` long enough for in-flight requests. For models that need minutes to load, pre-pull
the image, keep the model on a local volume or modelcar, and use a `startupProbe` with a generous `failureThreshold`.

## Read more

- https://kserve.github.io/website/latest/modelserving/v1beta1/custom/custom_model/
- https://kubernetes.io/docs/tasks/configure-pod-container/configure-liveness-readiness-startup-probes/
- https://kubernetes.io/docs/tasks/configure-pod-container/assign-memory-resource/
