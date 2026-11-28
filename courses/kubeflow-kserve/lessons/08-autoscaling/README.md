# Autoscaling in Standard mode

## Concept

How an InferenceService scales depends on the deployment mode. In *Serverless* mode Knative's autoscaler (KPA) scales on
concurrent requests per pod and can go to zero. In **Standard** mode, the one in this lab, KServe creates an ordinary
**HorizontalPodAutoscaler** for each component, and everything is plain Kubernetes:

- `minReplicas` / `maxReplicas` on the component (`spec.predictor`): the HPA's bounds. With neither set, a component is
  pinned to one replica (min = max = 1), so a service you never configured does not scale.
- `scaleMetric`: `cpu` (default) or `memory`; `scaleMetricType` chooses `Utilization` or `AverageValue`.
- `scaleTarget`: the target, by default 80 (percent of the container's **request**, for `Utilization`).
- `autoScaling.behavior` / `autoScaling.metrics` (this release): the HPA's behavior block and external metrics
  (for example Prometheus queries through KEDA), for scaling on request rate or queue depth instead of CPU.

CPU is measured by **metrics-server** (installed by this course) and compared with the *request*, so a container without a CPU
request cannot be autoscaled on utilization; the runtime in this lesson requests 100m. The HPA checks every 15 s, scales
up fast and down slowly: KServe's `autoscaler` config sets a 300 s scale-down stabilization window, so replicas stay for
about five minutes after the load ends.

**Scale to zero** is a Knative feature. In Standard mode `minReplicas: 0` is accepted but the HPA still keeps one pod
(try it): without KEDA or a similar addon there is no zero. CPU is also a poor signal for models that wait for a GPU;
serving platforms scale on queue depth, concurrency or request rate (the `inference` course does it with KEDA).

To make the load visible, the model server burns 20 ms of CPU per prediction (`PREDICT_COST_MS`), so about 15 requests a
second cost roughly 300m of CPU, three times what one 100m pod requests.

## The situation

`iris` has one replica and no scaling configuration. The Deployment `loadgen` (replicas 0) sends about 15
requests a second to it when you scale it up.

## Your task

1. Check `kubectl get hpa iris-predictor`: what are its bounds?
2. Configure `iris`: between 1 and 3 replicas, `scaleMetric: cpu`, `scaleTarget: 50`.
3. Run the load generator, watch the HPA add replicas, then switch the generator off.

`kdrill verify` checks the four settings on the InferenceService (`maxReplicas: 3`, `minReplicas` 1 or unset, `cpu`,
`scaleTarget: 50`); that KServe owns the HPA and its max and target match; that metrics-server answers; then **it starts
the load generator itself**, waits up to 110 s for at least two ready replicas (not more than 3), and stops the generator.
A passing run takes about 1 to 2 minutes.

## Useful commands

    kubectl get hpa iris-predictor
    kubectl get hpa iris-predictor -w
    kubectl top pod
    kubectl scale deploy loadgen --replicas=1
    kubectl get pods -l serving.kserve.io/inferenceservice=iris
    kubectl explain inferenceservice.spec.predictor.autoScaling

## On a real cluster

Use a Prometheus-based metric (requests in flight, tokens per second) for anything GPU-bound, set
`scaleDownStabilizationWindow` generously for expensive-to-load models, and add a PodDisruptionBudget. Knative Serverless
mode (or KEDA with the `keda-otel-scaler` add-on, which KServe supports for `autoScaling`) is what gives scale to zero.

## Read more

- https://kserve.github.io/website/latest/modelserving/autoscaling/autoscaling/
- https://kubernetes.io/docs/tasks/run-application/horizontal-pod-autoscale/
- https://kserve.github.io/website/latest/admin/kubernetes_deployment/
