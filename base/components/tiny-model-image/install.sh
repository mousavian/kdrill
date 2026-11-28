# The model server and transformer of the kubeflow-kserve course (kdrill.local/tiny-model): built once on the
# host from base/images/tiny-model (python:3.13-alpine, standard library only, about 70 MB) and imported into
# the cluster on every start.
"$KDRILL_HOME/base/images/tiny-model/build.sh" >/dev/null || die "could not build or import the tiny-model image"
info "$(grep -m1 '^TINY_MODEL_VERSION=' "$KDRILL_HOME/base/images/tiny-model/build.sh" | sed 's/TINY_MODEL_VERSION=/kdrill.local\/tiny-model:/') is in the cluster"
