Apply the two drafts and ask each service who serves it (`curl -si ... | grep -i x-served-by`). What does a service
that names no runtime get? Selection looks at the namespace's ServingRuntimes first, then at the ClusterServingRuntimes,
and only considers runtimes that match the format and are `autoSelect: true`; `priority` orders equals.
---
`tiny-debug` must not be selected automatically: remove `autoSelect: true` (and `priority`) from its format. A service
that wants it names it: `spec.predictor.model.runtime: tiny-debug`. Services that exist already keep their pods until
something restarts them, which is why the lesson also checks a freshly created one.
---
See solution/:

    kubectl apply -f solution/runtime-debug.yaml
    kubectl apply -f solution/iris-debug.yaml
