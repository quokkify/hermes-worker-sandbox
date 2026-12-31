# 🧰 hermes-worker-sandbox

> A terminal image in which Hermes kanban workers clone, build and test repositories.

- ✅ Python 3.13, Node.js 24 and JDK 21 in one image
- ✅ Built only on Docker Official Images, pinned by digest
- ✅ Holds packages and a self-test: no agent logic, no secrets
- ✅ Rebuilt weekly and published only when its contents change
- ✅ `linux/amd64`

[![Build](https://img.shields.io/github/actions/workflow/status/quokkify/hermes-worker-sandbox/build.yml?branch=main&label=build)](https://github.com/quokkify/hermes-worker-sandbox/actions/workflows/build.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

---

## ⚡ Quick start

```sh
docker pull ghcr.io/quokkify/hermes-worker-sandbox:stable
docker run --rm --network none ghcr.io/quokkify/hermes-worker-sandbox:stable sandbox-selftest
```

A Hermes profile uses it as its terminal backend:

```yaml
terminal:
  backend: docker
  docker_image: ghcr.io/quokkify/hermes-worker-sandbox:stable
```

---

## 📦 What is inside

| Component          | Details                                                                                        |
| ------------------ | ---------------------------------------------------------------------------------------------- |
| Base               | `python:3.13-slim-trixie`, pinned by digest                                                    |
| Node.js            | Copied from `node:24-trixie-slim`, pinned by digest; `npm`, `npx`, `corepack` (`yarn`, `pnpm`) |
| JDK                | `openjdk-21-jdk-headless`; Gradle comes from each project's wrapper                            |
| Command-line tools | `git`, `gh`, `openssh-client`, `ripgrep`, `jq`                                                 |
| Python tools       | `uv`, `pipenv`, `poetry`, pinned in [`requirements.txt`](requirements.txt)                     |
| git credentials    | `gh auth git-credential` for `github.com`; `gh` reads `GH_TOKEN` from the environment          |
| `sandbox-selftest` | No arguments; exit 0 means every tool above starts                                             |

`HOME` is `/opt/home`, writable for any uid, so the tools keep their caches there. The Python tools
are installed system-wide by root: a worker installs project dependencies into a virtual environment.

Everything that is not a package comes from [`rootfs/`](rootfs), copied as is.

> The two base digests and the three Python tools are pinned and updated by pull request.
> Debian packages are refreshed by the weekly rebuild.

---

## 🏷️ Tags and labels

| Tag            | Meaning                                          |
| -------------- | ------------------------------------------------ |
| `:stable`      | Moves to the newest image whose contents changed |
| `:YYYYMMDD-rN` | Immutable; kept for rollback, never rebuilt      |

The image carries the label `org.quokkify.hermes-sandbox.role=base`. Consumers find the base image
by it, and an image built on top must set the label to another value.

---

## 🔄 Build and release

One workflow builds, tests and publishes the image: see [`docs/build.md`](docs/build.md).

```sh
docker build -t hermes-worker-sandbox:candidate .
sh tests/selftest.sh hermes-worker-sandbox:candidate
sh tests/composition.sh hermes-worker-sandbox:candidate
sh tests/ci-publish.sh
```

---

## ➕ Proposing a tool

1. Add the tool: a Debian package to `apt-get install` in the [`Dockerfile`](Dockerfile), or `name==version` to [`requirements.txt`](requirements.txt).
2. Add a `check` line to [`sandbox-selftest`](rootfs/usr/local/bin/sandbox-selftest) that fails without it.
3. If agents need usage notes, update the skill's `SKILL.md` in `quokkify/skills` in a separate pull request.

Rules for the pull request (public, never merged automatically):

- Search open pull requests and issues first; if one exists, add to it instead of opening another.
- Only the package line and the self-test check; branch `agent/<package>` when an agent opens it.
- Describe only the capability. Never file names, people, projects, chats or servers.
- Packages come only from Debian and PyPI: no other repositories, URLs, local files or build commands.

`CODEOWNERS` names the reviewer. `main` is protected by a ruleset: a pull request, the `build-test` check and a
code-owner approval. Automated contributors use an identity that is not an administrator and is not in the
ruleset's bypass list; the image is published only from `main`.

---

## 📄 License

[MIT](LICENSE)
