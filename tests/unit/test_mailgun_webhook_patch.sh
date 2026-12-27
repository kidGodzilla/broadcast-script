#!/bin/bash

# The build-time patch of Broadcast's mailgun_webhook.rb (t10186). Mailgun
# returns Broadcast's receipt id in event-data.user-variables; the vendor code
# read only message headers, so every webhook matched no receipt and bounces
# and complaints were never recorded. These tests apply the real patch to a
# stand-in carrying the vendor lookup line and run it against Mailgun-shaped payloads.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"

source "$SCRIPT_DIR/../test_framework.sh"

PATCH="$PROJECT_ROOT/patches/mailgun_webhook_user_variables.rb"
STANDIN="$PROJECT_ROOT/tests/fixtures/mailgun_webhook_standin.rb"
CHECK="$PROJECT_ROOT/tests/fixtures/mailgun_webhook_check.rb"
EXPECTED=$'[:bounce, :hard]\n[:update, [:complaint]]\n[:spam]\n[:update, [:delivered, :delivered_at]]'

test_unpatched_lookup_records_nothing() {
    local out
    out=$(ruby "$CHECK" "$STANDIN")
    assert_equals "" "$out" "the vendor lookup drops user-variables events (the bug)"
}

test_patched_records_bounce_complaint_delivery() {
    local tmp out
    tmp=$(mktemp)
    cp "$STANDIN" "$tmp"
    ruby "$PATCH" "$tmp" >/dev/null
    out=$(ruby "$CHECK" "$tmp")
    rm -f "$tmp"
    assert_equals "$EXPECTED" "$out" "patched code records each event once; an id-less event matches nothing"
}

test_patch_fails_when_vendor_line_changes() {
    local tmp code
    tmp=$(mktemp)
    cp "$STANDIN" "$tmp"
    ruby "$PATCH" "$tmp" >/dev/null
    ruby "$PATCH" "$tmp" >/dev/null 2>&1
    code=$?
    rm -f "$tmp"
    assert_not_equals "0" "$code" "a second run (vendor line gone) must fail the build"
}

test_dockerfile_applies_the_patch() {
    assert_contains "$(cat "$PROJECT_ROOT/Dockerfile")" "mailgun_webhook_user_variables.rb /rails/app/models/concerns/mailgun_webhook.rb" "Dockerfile runs the patch"
    assert_contains "$(cat "$PROJECT_ROOT/.dockerignore")" "!patches/" "patches are in the build context"
}

run_mailgun_webhook_patch_tests() {
    echo "=========================================="
    echo "Mailgun webhook patch tests"
    echo "=========================================="

    init_test_framework

    run_test "test_unpatched_lookup_records_nothing" test_unpatched_lookup_records_nothing
    run_test "test_patched_records_bounce_complaint_delivery" test_patched_records_bounce_complaint_delivery
    run_test "test_patch_fails_when_vendor_line_changes" test_patch_fails_when_vendor_line_changes
    run_test "test_dockerfile_applies_the_patch" test_dockerfile_applies_the_patch

    local result
    print_test_summary
    result=$?

    cleanup_test_framework
    return $result
}

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    run_mailgun_webhook_patch_tests
fi
