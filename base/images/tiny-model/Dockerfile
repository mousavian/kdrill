# kdrill.local/tiny-model: a tiny model server for the kubeflow-kserve course. Standard library only
# (no pip, no network at build time beyond the base image), so it builds in seconds and runs in about 20 MB of RAM.
# python:3.13-alpine is the multi-arch image (linux/amd64, linux/arm64) the inference course already uses.
FROM docker.io/library/python@sha256:9ef1a599f863231c3d91e941389bfdc4a2d6070557243d54df1a4e57015b960e
WORKDIR /app
COPY app/ /app/
RUN adduser -D -u 1000 kd && chmod -R a+rX /app
USER 1000
EXPOSE 8080
ENTRYPOINT ["python", "-u", "/app/server.py"]
