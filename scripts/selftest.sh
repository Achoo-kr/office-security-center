#!/bin/sh
# syncept selftest — verifies the harness against the host's Elixir/OTP.
# Run once after installing the skill or upgrading Elixir:
#   sh scripts/selftest.sh
# POSIX sh; no dependencies beyond elixir/elixirc on PATH. Exit 0 = ALL GREEN.
set -e
ELIXIR_ERL_OPTIONS="${ELIXIR_ERL_OPTIONS:-} +fnu"; export ELIXIR_ERL_OPTIONS

SKILL="$(cd "$(dirname "$0")/.." && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

echo "== syncept selftest"
elixir --version | tail -1

echo "-- [1/5] spec_check: worked example must be ALIVE"
cp -r "$SKILL/references/worked-example/docs" "$WORK/docs"
( cd "$WORK" && elixir "$SKILL/scripts/spec_check.exs" --docs docs >/dev/null )
echo "   ok"

echo "-- [2/5] spec_check: must catch a planted C3 violation"
sed 's/manage commitments/manage commitments via Availability/' \
  "$WORK/docs/concepts/reserving.md" > "$WORK/docs/concepts/_tmp" \
  && mv "$WORK/docs/concepts/_tmp" "$WORK/docs/concepts/reserving.md"
if ( cd "$WORK" && elixir "$SKILL/scripts/spec_check.exs" --docs docs >/dev/null 2>&1 ); then
  echo "   FAIL: planted C3 violation was not detected"; exit 1
fi
cp "$SKILL/references/worked-example/docs/concepts/reserving.md" "$WORK/docs/concepts/reserving.md"
echo "   ok (BROKEN as expected)"

echo "-- [3/5] concept_gen: generate + compile with --warnings-as-errors"
( cd "$WORK" \
  && elixir "$SKILL/scripts/concept_gen.exs" docs/concepts/reserving.md --app Selftest >/dev/null \
  && elixir "$SKILL/scripts/concept_gen.exs" docs/concepts/karma.md --app Selftest >/dev/null \
  && mkdir -p beam \
  && elixirc --warnings-as-errors -o beam lib/selftest/concepts/*.ex >/dev/null )
echo "   ok"

echo "-- [4/5] generated test skeleton runs under ExUnit (stub flunks expected)"
( cd "$WORK" && elixir -pa beam -e '
ExUnit.start(autorun: false, formatters: [])
Code.require_file("test/selftest/concepts/karma_test.exs")
r = ExUnit.run()
IO.puts("   ok (" <> Integer.to_string(r.total) <> " stub tests, " <> Integer.to_string(r.failures) <> " expected flunks)")
if r.total == 0, do: System.halt(1)' )

echo "-- [5/5] sync engine template: live cascade + provenance"
elixir "$SKILL/scripts/selftest_e2e.exs"

echo "== selftest: ALL GREEN"
