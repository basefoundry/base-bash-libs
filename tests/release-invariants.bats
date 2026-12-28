#!/usr/bin/env bats

load ../lib/bash/tests/test_helper.sh

setup_file() {
    # Share repository preparation, never a mutable candidate or invariant result.
    git clone --local "$BASE_REPO_ROOT" "$BATS_FILE_TMPDIR/source-repo" >/dev/null
}

setup() {
    setup_test_tmpdir
}

@test "release invariants compare the candidate tree with the published GA baseline" {
    run env -u BASE_HOME BASE_CACHE_DIR="$TEST_TMPDIR/cache" \
        "$BASE_REPO_ROOT/tests/release-invariants.sh"
    [ "$status" -eq 0 ]
    candidate_version="$(<"$BASE_REPO_ROOT/VERSION")"
    [[ "$output" == *"candidate_version=$candidate_version candidate_ref=HEAD compatibility_ref=v2.0.0"* ]]
    [[ "$output" == *"provenance=published GA tag from first-party-cutover.yaml"* ]]
}

@test "release invariants keep the published GA baseline when VERSION advances" {
    candidate_repo="$TEST_TMPDIR/candidate-repo"
    git clone --local "$BATS_FILE_TMPDIR/source-repo" "$candidate_repo" > /dev/null
    printf '2.2.0\n' > "$candidate_repo/VERSION"

    run env -u BASE_HOME BASE_CACHE_DIR="$TEST_TMPDIR/candidate-cache" \
        "$candidate_repo/tests/release-invariants.sh"
    [ "$status" -eq 0 ]
    [[ "$output" == *"candidate_version=2.2.0 candidate_ref=HEAD compatibility_ref=v2.0.0"* ]]
    [[ "$output" == *"provenance=published GA tag from first-party-cutover.yaml"* ]]
}

@test "release invariants reject a committed stable downgrade against the published baseline" {
    candidate_repo="$TEST_TMPDIR/downgraded-candidate"
    git clone --local "$BATS_FILE_TMPDIR/source-repo" "$candidate_repo" > /dev/null
    git -C "$candidate_repo" config user.name "Release invariant test"
    git -C "$candidate_repo" config user.email "release-invariant-test@example.invalid"
    perl -0pi -e 's/(  - name: gh\n.*?    stability: )stable/$1preview/s; s/(  - name: gh\n.*?    since: )2[.]0[.]0/$1unreleased/s' \
        "$candidate_repo/base_api_manifest.yaml"
    (cd "$candidate_repo" && scripts/api-manifest generate base_api_manifest.yaml docs/api-reference.md)
    git -C "$candidate_repo" add VERSION base_api_manifest.yaml docs/api-reference.md
    git -C "$candidate_repo" commit -m "test: downgrade stable API fixture" > /dev/null

    run env -u BASE_HOME BASE_CACHE_DIR="$TEST_TMPDIR/downgraded-cache" \
        "$candidate_repo/tests/release-invariants.sh"

    [ "$status" -ne 0 ]
    [[ "$output" == *"compatibility_ref=v2.0.0"* ]]
    [[ "$output" == *"stable module 'gh' was downgraded"* ]]
}

@test "release invariants accept an additive candidate against the published baseline" {
    candidate_repo="$TEST_TMPDIR/additive-candidate"
    git clone --local "$BATS_FILE_TMPDIR/source-repo" "$candidate_repo" > /dev/null
    git -C "$candidate_repo" config user.name "Release invariant test"
    git -C "$candidate_repo" config user.email "release-invariant-test@example.invalid"
    current_version="$(<"$candidate_repo/VERSION")"
    IFS=. read -r current_major current_minor current_patch <<< "$current_version"
    additive_version="${current_major}.${current_minor}.$((current_patch + 1))"
    printf '%s\n' "$additive_version" > "$candidate_repo/VERSION"
    git -C "$candidate_repo" add VERSION
    git -C "$candidate_repo" commit -m "test: advance candidate version" > /dev/null

    run env -u BASE_HOME BASE_CACHE_DIR="$TEST_TMPDIR/additive-cache" \
        "$candidate_repo/tests/release-invariants.sh"

    [ "$status" -eq 0 ]
    [[ "$output" == *"candidate_version=$additive_version candidate_ref=HEAD compatibility_ref=v2.0.0"* ]]
}
