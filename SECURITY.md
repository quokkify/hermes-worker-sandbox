# 🔐 Security policy

> The image is a toolbox: it holds no credentials and no agent logic. Whoever starts a
> container from it decides the isolation flags, the mounted directories and the tokens
> passed in the environment.

---

## ✅ Supported versions

| Tag            | Fixes                                |
| -------------- | ------------------------------------ |
| `:stable`      | yes                                  |
| `:YYYYMMDD-rN` | no; kept for rollback, never rebuilt |

---

## 🚨 Reporting a vulnerability

Use GitHub's private vulnerability reporting for this repository. Do not open a public issue
with exploit details or credentials.

Include:

- the image tag or digest;
- reproduction steps;
- the impact and any suggested mitigation.

A report is acknowledged as soon as practical; disclosure is coordinated once a fixed image is published.

---

## 🚧 Public content boundary

This repository is public. Never commit credentials, IP addresses outside the documentation ranges,
home directory paths, personal names, chat identifiers or host names.
CI enforces part of this with `tests/public-boundary.sh` and gitleaks; the rest is the reviewer's job.
