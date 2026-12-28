# base-bash-libs Release Process

This repository declares its release contract in
[`base_manifest.yaml`](../base_manifest.yaml). It is consumed by Base's guarded
release commands and is the source of truth for the version file, changelog,
GitHub Release, and Homebrew handoff.

The repository release line and its temporary publication gates are defined in
the [versioning policy](versioning-policy.md). Always enter the release workflow
through [`scripts/release`](../scripts/release); do not invoke
`basectl release` directly. The repository guard validates the candidate before
delegating safe operations to Base's generic release machinery.
The shared provider, platform, license, and release-artifact rules are
summarized in the [Base ecosystem platform, license, and release
policy](https://github.com/basefoundry/base/blob/main/docs/ecosystem-policy.md).

## Standard Sequence

1. Create or choose a release issue and set its repository Project metadata.
2. Create a release-preparation branch and dedicated worktree from
   `origin/main`.
3. Prepare the release metadata in the release-preparation branch. Move the
   relevant `Unreleased` entries in `CHANGELOG.md` into a dated release
   section. Update `VERSION`, the top release row in `README.md`, the
   current-release commit pin in `README.md`, `docs/versioning-policy.md`, and
   `docs/v2/quickstart.md`, and the `version=` line in
   `lib/bash/base-bash-libs.release` to the same version. Keep the pin's tag,
   full commit, and release-asset wording aligned with the release being
   prepared, and update the documentation-contract expectation in the same
   pull request.
   Leave that checked-in metadata's `commit=unknown` and
   `dirty_state=unknown` placeholders intact: the release artifact builder
   writes the final commit identity into its private staged copy. Ordinary
   pull requests do not change `VERSION` or the embedded release version.
4. Validate the candidate and perform a candidate rehearsal before merging the
   preparation pull request. The rehearsal is intentionally bound to the
   clean preparation-branch commit, not to a tag that does not exist yet:

   ```bash
   candidate_commit="$(git rev-parse HEAD)"
   scripts/release-artifact build --version X.Y.Z --commit "$candidate_commit" \
     --output /private/tmp/base-bash-libs-X.Y.Z
   scripts/release-artifact verify /private/tmp/base-bash-libs-X.Y.Z \
     --commit "$candidate_commit"
   ```

   Run the full validation before opening the pull request:

   ```bash
   ./tests/validate.sh
   git diff --check
   ```

5. Open and merge the release-preparation pull request. Return to the
   existing clean local `main` checkout, fast-forward it to the current remote
   default branch, and capture the merge commit that will be the immutable
   source for the release. Keep `main` checked out: the shared publisher rejects
   detached HEADs and any local HEAD that differs from live origin/main.

   ```bash
   git fetch origin main
   git switch main
   git merge --ff-only origin/main
   release_commit="$(git rev-parse HEAD)"
   scripts/release refs --version X.Y.Z
   scripts/release-artifact build --version X.Y.Z --commit "$release_commit" \
     --output /private/tmp/base-bash-libs-X.Y.Z-final
   scripts/release-artifact verify /private/tmp/base-bash-libs-X.Y.Z-final \
     --commit "$release_commit"
   ```

   The final asset is built from the real merged commit while the tag is still
   absent. Do not invent a tag or use a future tag SHA: `scripts/release refs`
   is the read-only guard that confirms the name is available, and publication
   creates the immutable annotated tag only after the final checks pass.

   The output contains a deterministic archive, an SPDX 2.3 SBOM, a
   reproducibility/provenance statement, and a checksum manifest. The archive
   embeds `lib/bash/base-bash-libs.release` with the exact release version,
   tag commit, `dirty_state=clean`, and `provenance=release-artifact`; this
   metadata is generated in the artifact rather than committed with a
   self-referential commit hash. Offline verification requires exactly one
   same-version archive, SBOM, provenance statement, and checksum manifest.
   The checksum manifest must cover every mandatory asset exactly once, while
   the provenance subject, SBOM namespace/package, and embedded metadata must
   agree on the archive digest, version, and full source commit. Treat any
   missing, duplicate, traversal-bearing, or inconsistent record as a failed
   release gate; do not choose one asset from an ambiguous directory.
   Archive file and directory timestamps are normalized in UTC, path ordering
   uses the `C` locale, and archive creation supports GNU tar and bsdtar only;
   other tar implementations fail closed rather than claiming reproducibility.
   Generate the repository component row for the ecosystem BOM from the same
   immutable merged commit. Keep the logical macOS 14 support-platform value in
   the row; the active hosted validation for that platform runs on macOS 15:

   ```bash
   scripts/release-bom-row --version X.Y.Z --commit "$release_commit" \
     --platform macos-14 --platform ubuntu-24.04 \
     --evidence https://github.com/basefoundry/base-bash-libs/actions/runs/<passed-run-id> \
     --output /private/tmp/base-bash-libs-X.Y.Z-row.json
   ```

   Replace `<passed-run-id>` with the real hosted validation run for the exact
   release commit; a placeholder or `run://` URI is not platform evidence.
   Record both Ubuntu and the macOS support-platform results before claiming
   the component row passed.

   The release-invariant stage derives two API references from the checked-out
   release contract. It validates the candidate tree at `HEAD` against the
   published compatibility baseline from `first-party-cutover.yaml`, including
   when `VERSION` has advanced for release preparation. Both references and
   provenance are printed in diagnostics. `BASE_BASH_LIBS_COMPATIBILITY_REF`
   remains available for explicit audited fixture overrides, but is not needed
   for the documented local or CI command.

6. Inspect the release from the merged repository root. Pin the accepted,
   clean merged Base publisher through `BASE_BASH_RELEASE_BASECTL`; record its
   full commit and version, resolved `base_cli` provider path/commit or
   installed distribution version, and Python environment. Keep that exact
   tooling environment for every command below. Supply the four verified
   final files explicitly, without a separate ecosystem BOM:

   ```bash
   final_assets=/private/tmp/base-bash-libs-X.Y.Z-final
   release_assets=(
     --asset "$final_assets/base-bash-libs-vX.Y.Z.tar.gz"
     --asset "$final_assets/base-bash-libs-vX.Y.Z.spdx.json"
     --asset "$final_assets/base-bash-libs-vX.Y.Z.provenance.json"
     --asset "$final_assets/base-bash-libs-vX.Y.Z.SHA256SUMS"
   )
   scripts/release check --version X.Y.Z --manifest base_manifest.yaml "${release_assets[@]}"
   scripts/release plan --version X.Y.Z --manifest base_manifest.yaml "${release_assets[@]}"
   scripts/release notes --version X.Y.Z --manifest base_manifest.yaml
   scripts/release publish --version X.Y.Z --manifest base_manifest.yaml \
     "${release_assets[@]}" --dry-run
   ```

   The `refs` preflight is mandatory before any real publication attempt. It
   fails closed if the candidate tag exists locally or on `origin`, or if
   either side cannot be inspected. A component release is not gated by a
   future Base ecosystem BOM. An explicitly governed BOM can still be passed
   to check or publish when a separate owning contract requires it.

   A release issue may additionally require a networkless pre-merge candidate
   rehearsal with the real pinned publisher. Clearly label fixture-controlled
   Git/GitHub responses and candidate assets in that evidence; they are not a
   live readiness pass. Production checks must continue to reject an unmerged
   preparation branch. Rebuild final assets from the actual merged commit
   and repeat the live, read-only checks without fixture controls.

7. Publish only after the readiness checks, release-class/bake requirements,
   and explicit downstream-handoff disposition pass. Use `--yes` only from a
   trusted non-interactive release shell, with the same accepted tooling and
   exact verified files:

   ```bash
   scripts/release publish --version X.Y.Z --manifest base_manifest.yaml \
     "${release_assets[@]}" --yes
   ```

   The shared publisher creates the annotated tag and mutable release draft,
   stages the notes and all four canonical assets, and downloads/byte-verifies
   them before changing the draft into an immutable published release. Stop
   on missing or mismatched notes, names, sizes or SHA256 values. Never upload
   mandatory assets after publication or replace a published version. Record
   the draft asset evidence and publication order on the release issue.

8. Read back the annotated `vX.Y.Z` tag, its peeled full commit and the
   non-draft GitHub Release for `basefoundry/base-bash-libs`. Require
   `immutable: true` and exactly the expected canonical assets. Then perform
   the remote completion check from a clean checkout:

   ```bash
   scripts/release-artifact verify-remote --version X.Y.Z --commit "$release_commit" \
     --output /private/tmp/base-bash-libs-X.Y.Z-remote
   ```

   This check reads the published release, rejects draft or mismatched tags,
   requires all four canonical assets, downloads them into private staging,
   and runs the same offline verifier against the expected commit. A missing
   or partial upload fails closed and leaves no verification directory, so a
   retry cannot accidentally consume a partial asset set. Record the public
   URLs, sizes and digests together with the immutable/tag readback.

## SBOM Interoperability

The SPDX 2.3 SBOM format is versioned with the release: releases before v2.2.0
retain their published SHA256-only file records, while v2.2.0 and later include
both SHA256 and the SHA1 checksum required by SPDX 2.3 file records. The Linux
and macOS validation jobs independently parse and semantically validate each
candidate SBOM with `spdx-tools==0.8.5`; macOS also exercises the `shasum -a 1`
checksum path. Both jobs check a parseable negative fixture that must produce
exactly one semantic error, specifically the missing SHA1 checksum. This
validation does not rewrite or replace any already-published release asset;
corrected SBOMs are produced only for a future authorized release.

## Homebrew Handoff

The release contract requires the tap-owned formula
`basefoundry/base/base-bash-libs` in `basefoundry/homebrew-base`.

After the GitHub Release and its verified canonical source asset exist:

1. Create a tap release branch and update `Formula/base-bash-libs.rb` to the
   uploaded canonical archive URL, version, SHA256, and version assertions in
   the formula test. Do not use GitHub's automatic `archive/refs/tags/...` URL
   for v2. Read back the exact release asset and checksum before opening the
   tap pull request.
2. Validate the formula from the tap checkout:

   ```bash
   brew install --build-from-source Formula/base-bash-libs.rb
   brew test basefoundry/base/base-bash-libs
   brew audit --new --formula Formula/base-bash-libs.rb
   ```

3. Publish any tap bottle artifacts required by the tap policy, then open and
   merge the tap pull request.
4. Smoke-test a consumer install and verify that `BASE_BASH_LIBS_VERSION` and
   the `base-bash` launcher report the new version.

## Base Handoff

Base pins this repository by full commit SHA in its GitHub Actions workflows.
After the release, update the Base pin to the release commit, run Base's
source-checkout and integration tests, and record the dependency update in the
Base changelog when it is user-visible or release-relevant.

## Finish

Record the library release URL, asset checksums and provenance, Homebrew tap
pull request, and Base dependency pull request on the release issue. Remove the
release worktree and merged branches when safe. Do not publish a release while
the worktree is dirty, the version metadata disagrees, the changelog section is
missing, the repository release guard blocks the candidate, or a declared
downstream handoff has not been completed or explicitly deferred. When the
maintainer authorizes a post-publication handoff, record its separate owner,
issue or filing trigger, evidence deliverable and deadline before publication;
that recorded disposition satisfies the pre-publication routing gate, while
the actual handoff remains open until verified. Do not imply that routing is
completion or silently change an already published Base BOM.
