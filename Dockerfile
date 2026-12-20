# Terminal sandbox for Hermes kanban workers: Python, Node.js, a JDK and the
# command-line tools a worker needs to clone, build and test a repository.
# Both bases are Docker Official Images, pinned by digest.
FROM node:24-trixie-slim@sha256:fc3d17e5f2086c620cceb5410af6a7b1e44e6e3079865fbd991101784c896fe6 AS node

FROM python:3.13-slim-trixie@sha256:608ead88b4be5e5f73e861b3fc7cc07076c9565a907051140a252e4d7be36534

# Consumers find the image by this label; child images relabel themselves.
LABEL org.quokkify.hermes-sandbox.role=base

# Node.js from the official image, with the launchers it ships as symlinks.
COPY --from=node /usr/local/bin/node /usr/local/bin/node
COPY --from=node /usr/local/lib/node_modules /usr/local/lib/node_modules
RUN ln -s node /usr/local/bin/nodejs \
    && ln -s ../lib/node_modules/npm/bin/npm-cli.js /usr/local/bin/npm \
    && ln -s ../lib/node_modules/npm/bin/npx-cli.js /usr/local/bin/npx \
    && ln -s ../lib/node_modules/corepack/dist/corepack.js /usr/local/bin/corepack \
    && corepack enable

# JDK 21 serves Gradle projects; Gradle itself comes from each project's wrapper.
# git authenticates to github.com through gh, which reads GH_TOKEN from the environment.
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        git gh openssh-client ca-certificates ripgrep jq openjdk-21-jdk-headless \
    && rm -rf /var/lib/apt/lists/* \
    && git config --system credential.https://github.com.helper "" \
    && git config --system --add credential.https://github.com.helper "!gh auth git-credential"

COPY requirements.txt /tmp/requirements.txt
RUN pip install --no-cache-dir -r /tmp/requirements.txt \
    && rm /tmp/requirements.txt

COPY rootfs/ /

# Containers run under the caller's uid, which has no passwd entry here. npm, uv,
# poetry, pipenv, corepack and Gradle all keep their caches under HOME, so it has
# to exist and be writable for any uid.
RUN mkdir -m 1777 /opt/home
ENV HOME=/opt/home
