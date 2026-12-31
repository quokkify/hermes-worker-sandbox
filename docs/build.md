# 🔄 Build and release

> One workflow builds, tests and publishes `ghcr.io/quokkify/hermes-worker-sandbox`.

- ✅ Native build on `ubuntu-24.04` (`linux/amd64`)
- ✅ Pull request code runs only with a read-only token
- ✅ The pushed image is byte-for-byte the tested one
- ✅ A new `:stable` digest always means new content

[`.github/workflows/build.yml`](../.github/workflows/build.yml) runs on pull requests, pushes to `main`,
every Saturday at 03:30 UTC, and on manual dispatch (optional `force`).

---

## 🧱 Jobs

```text
meta → build-test → publish (main only)
              ↘ report-failure (on failure, main only)
```

| Job              | Permissions       | What it does                                                             |
| ---------------- | ----------------- | ------------------------------------------------------------------------ |
| `meta`           | none              | Picks the immutable tag and the creation time                            |
| `build-test`     | read              | Builds, tests, measures and compares the candidate; uploads it on `main` |
| `publish`        | `packages: write` | Pushes the tested archive by digest and moves the tags if content changed |
| `report-failure` | `issues: write`   | Opens or comments on a `build-failure` issue                             |

### build-test

1. `tests/public-boundary.sh` and `tests/ci-publish.sh` (the publishing rules against a fake registry).
2. Build with `--pull` into one archive (a `docker load` tar that is also an OCI layout). Push, schedule and dispatch builds use no layer cache, so apt packages are refreshed.
3. Record the manifest and config digests, then load the archive.
4. `tests/selftest.sh`: `sandbox-selftest` under the reduced flag set a consumer uses, and the `org.quokkify.hermes-sandbox.role=base` label.
5. `tests/composition.sh`: the composition shows every kind of change, and a new version label is not one.
6. Size budget.
7. Composition snapshot (`ci/composition.sh`: image settings, Dockerfile instructions, `dpkg-query -W`, `pip freeze`, global npm packages, runtime versions, and mode, owner and sha256 of everything in `/usr/local/bin`), compared with the published `:stable` pulled anonymously, kept as an artifact.
8. On `main` only: upload the tested archive. Nothing is pushed here.

### publish

- Runs only the `ci/` scripts of its own commit.
- Stops without failing when its commit is no longer the head of `main`.
- Does nothing more when the composition is unchanged and `force` is not set: no digest is pushed.
- Otherwise pushes the archive by digest with `skopeo copy --preserve-digests`: the archive must carry the recorded digests, and the registry must serve the same ones.
- Moves the tags when the composition changed, `force` is set, or `:stable` does not exist yet. Both tags point at the pushed manifest itself (`--prefer-index=false`).

---

## 🔐 Trust

- Pull request code only ever runs with a read-only token.
- The registry write token exists only in `publish`.
- Outside pull requests, `main` is trusted.
- Third-party actions are pinned by commit SHA with a version comment; `quokkify/ci-kit` workflows follow the template's tag pin, moved by `ci-kit update`.

---

## 🏷️ Tags

| Tag            | Meaning                                                    |
| -------------- | ---------------------------------------------------------- |
| `:stable`      | Moving; consumers pull it                                  |
| `:YYYYMMDD-rN` | Immutable; `N` is the workflow run number; never rebuilt   |

---

## 🔁 Re-runs

| Action                             | Result                                                                                  |
| ---------------------------------- | --------------------------------------------------------------------------------------- |
| Re-run an old run                  | Publishes nothing: its commit is no longer the head of `main`                           |
| "Re-run failed jobs" on the latest | Reuses the tested archive and version; works within one day (archive retention)         |
| Full re-run of the latest          | Rebuilds with a new digest; same content → nothing to publish, or fails at the dated tag |

The dated tag is never moved to another image. When the registry does not clearly answer whether
it exists, publishing stops, also with `force`.

---

## 🚀 First publication

`build-test` reads `:stable` anonymously, so for a package that was never pushed it only learns "unknown".
`publish` decides after pushing the digest: "not found" for `:stable` means "not published yet" and publishes.
A plain first push to `main` therefore publishes without `force`. Any other registry answer fails the build;
a manual run with `force` then publishes after the same checks.

> One-time step: set the package visibility to **public**. Consumers pull `:stable` anonymously,
> and until then the next build fails because `build-test` cannot read `:stable`.

---

## 📏 Size budget

The unpacked image may be at most **1200 MB**, measured by `ci/size-budget.sh` as `du -sxm /` run as root
inside the candidate (first measurement: 867 MB). Exceeding it fails the build.
Raising it is a deliberate pull request that changes `SIZE_BUDGET_MB` in the workflow.
