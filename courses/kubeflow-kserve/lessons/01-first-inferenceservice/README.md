# Your first InferenceService

## Concept

**KServe** serves machine-learning models on Kubernetes. Its main resource is the **InferenceService**: you say
*what* to serve, and the KServe controller builds everything around it. In this lab KServe runs in **Standard**
mode (older docs call it *RawDeployment*): the controller creates a plain Deployment, a Service and a
HorizontalPodAutoscaler for each component of the service (`<name>-predictor`). The other mode, *Serverless*,
needs Knative and Istio and is not installed here; Standard is the simpler path and the one most teams start with.

A `predictor` is a pod template. You can describe it in three ways, from most to least explicit: your own
`containers` (a custom predictor: any image that speaks HTTP), a `model` with a `modelFormat` that KServe maps to a
serving runtime (lessons 2 and 4), or a built-in framework field. This lesson uses a custom container: the
container **must be named `kserve-container`** (KServe renames a single unnamed container for you) and listens on
port 8080. KServe adds the environment variable `INFERENCE_SERVICE_NAME` and a readiness probe, so the
InferenceService is `Ready` only when the pod is.

The service is reached at `status.address.url`: the in-cluster DNS name of the predictor Service on port 80. The lab has
no ingress controller, so the client pod is the way in; KServe's ingress creation is switched off.

The model server is `kdrill.local/tiny-model`, a small program built for this course: a nearest-centroid classifier on
four flower measurements that answers the KServe **v1** protocol (`POST /v1/models/<name>:predict`) and **v2**
(lesson 5). It serves a built-in model when started with `--builtin`.

## The situation

`kubectl get deploy,svc` shows `iris-today`: the model server as a plain Deployment. The team wants it managed by
KServe. `manifests/isvc.yaml` is a draft InferenceService named `iris` with the same image. There is a pod called
`client` (curl) for sending requests.

## Your task

1. Apply the draft and see what KServe creates. Why does the InferenceService not become Ready?
2. Fix the draft (look at how `iris-today` starts the container) until `iris` is Ready.
3. Call it from `client`: the answers must match `iris-today`'s.

`kdrill verify` checks that `iris` is an InferenceService in Standard mode; that the Deployment, Service and HPA
`iris-predictor` exist and the Deployment and Service are **owned by the InferenceService** (a hand-made Deployment is
refused); that the container is called `kserve-container` and runs the tiny-model image; that the service is Ready
(it waits up to 25 s); that `status.address.url` is the predictor Service; and that three sample flowers are classified
exactly as `iris-today` does it, through the new Service.

## Useful commands

    kubectl apply -f manifests/isvc.yaml
    kubectl get isvc,deploy,svc,hpa,pods
    kubectl describe isvc iris
    kubectl logs deploy/iris-predictor
    kubectl exec client -- curl -s -d '{"instances":[[6.8,2.8,4.8,1.4]]}' http://iris-predictor/v1/models/iris:predict
    kubectl explain inferenceservice.spec.predictor      # field names only: this CRD ships without descriptions

## On a real cluster

Out of the box KServe is Serverless (Knative): scale to zero, revisions, `canaryTrafficPercent` and an Istio ingress
come with it. Standard mode gives up those and keeps Kubernetes-native behaviour (lesson 9 shows what that means for
canaries). Cloud installs also run cert-manager for the webhook certificates; this lab's installer makes a
self-signed one instead. The usual way to expose a service is an ingress or Gateway API route in front of the
predictor Service; `kubectl port-forward svc/iris-predictor 8080:80` also works from your laptop.

## Read more

- https://kserve.github.io/website/latest/get_started/first_isvc/
- https://kserve.github.io/website/latest/admin/kubernetes_deployment/
- https://kserve.github.io/website/latest/modelserving/v1beta1/custom/custom_model/
