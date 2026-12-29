#!/usr/bin/env bats
#
# FS-0057: in-cycle re-review trace convention — parser engine-drift contract.
#
# The skill publishes the exact regex the tick digest parser uses to extract
# the model, SHA, round number, and verdict from a trace comment (FS-0057
# SC-2, and the parser contract the skill's "Trace comment format" section
# documents). The published pattern must match under a byte-mode POSIX engine
# (`LC_ALL=C grep -E`): it is built from `(.+?)` and a literal ` - ` separator
# precisely so a bracket-expression escape whose meaning shifts across engines
# (`[^\n]`, GNU `\s`) can never drop a letter from the model name or corrupt
# the rationale separator.
#
# The engine-drift case set is the round-A review's remedy for the
# `[^\n]`-reads-as-literal-characters-in-ERE bug: one model name containing the
# letter `n` (and `s`, covering the GNU `\s` drift), one em-dash separator line
# that must be rejected, one abbreviated SHA, one missing round number.
#
# Every assertion runs the regex extracted from this change's SKILL.md — the
# published pattern itself, not a copy that could silently drift from it.

load "../FS-0001/helpers.bash"

# The 40-hex fixture SHA shared by the positive cases.
GOOD_SHA="3f9c1a2b4d5e6f708192a3b4c5d6e7f8091a2b3c"

setup() {
  REPO_ROOT="$(repo_root)"
  SKILL="$REPO_ROOT/skills/in-cycle-re-review/SKILL.md"
  assert_file_exists "$SKILL"
}

# published_regex <skill-path> — print the regex from the code block following
# the skill's "The exact regex used by the tick digest parser is:" sentence.
# Extracting it keeps the test honest about what is published and fails loudly
# if the block header or fences move.
published_regex() {
  awk '
    /^The exact regex used by the tick digest parser is:$/ { seen=1 }
    seen && /^```text$/ { inblock=1; next }
    inblock && /^```$/ { exit }
    inblock { print }
  ' "$1"
}

# matches_posix <regex> <line> — POSIX byte-mode match: LC_ALL=C grep -E.
# The C locale is deliberate: it is the byte-mode engine the skill's rationale
# paragraph argues about, and the engine under which the `[^\n]` class bug bit.
matches_posix() {
  local re="$1" line="$2"
  printf '%s\n' "$line" | LC_ALL=C grep -E -q -- "$re"
}

@test "SC-2: the published regex is present in the skill and parses a conforming trace" {
  local re
  re="$(published_regex "$SKILL")"
  [ -n "$re" ]
  matches_posix "$re" \
    "### ollama-cloud/deepseek-v4.1-flash delta re-review on $GOOD_SHA round 2: pass - no new findings"
}

@test "SC-2: a model name containing 'n' and 's' matches POSIX byte-mode grep -E" {
  # Regression test for the round-A finding: under POSIX ERE, the old class
  # `[^\n]` excludes the literal characters `\` and `n`, so any model name
  # containing `n` (and GNU `\s` likewise `s`) failed to match. The qualified
  # token anthropic/claude-sonnet-5 contains both letters.
  local re
  re="$(published_regex "$SKILL")"
  matches_posix "$re" \
    "### anthropic/claude-sonnet-5 delta re-review on $GOOD_SHA round 2: pass"
}

@test "SC-2: the skipped verdict with rationale parses" {
  local re
  re="$(published_regex "$SKILL")"
  matches_posix "$re" \
    "### anthropic/claude-sonnet-5 delta re-review on $GOOD_SHA round 3: skipped - review packet unavailable"
}

@test "SC-2: an em-dash separator is rejected under POSIX grep -E" {
  local re line
  re="$(published_regex "$SKILL")"
  line="### ollama-cloud/deepseek-v4.1-flash delta re-review on $GOOD_SHA round 2: pass — no new findings"
  if matches_posix "$re" "$line"; then
    fail "the published regex accepted a U+2014 em-dash separator"
  fi
}

@test "SC-2: an abbreviated SHA and a missing round number are rejected" {
  local re
  re="$(published_regex "$SKILL")"
  if matches_posix "$re" \
    "### ollama-cloud/deepseek-v4.1-flash delta re-review on 3f9c1a2b round 2: pass"; then
    fail "the published regex accepted an abbreviated SHA"
  fi
  if matches_posix "$re" \
    "### ollama-cloud/deepseek-v4.1-flash delta re-review on $GOOD_SHA: pass"; then
    fail "the published regex accepted a trace with no round number"
  fi
}

@test "SC-2: round 0 and a non-numeric round are rejected — the round slot is a positive integer" {
  local re
  re="$(published_regex "$SKILL")"
  for bad in 0 00 01 2x; do
    if matches_posix "$re" \
      "### ollama-cloud/deepseek-v4.1-flash delta re-review on $GOOD_SHA round $bad: pass"; then
      fail "the published regex accepted round $bad"
    fi
  done
  # A positive multi-digit round still parses.
  matches_posix "$re" \
    "### ollama-cloud/deepseek-v4.1-flash delta re-review on $GOOD_SHA round 10: pass"
}

@test "SC-2: the regex is engine-agnostic — no bracket-expression escapes, no GNU [[:space:]] drift via \\s" {
  local re
  re="$(published_regex "$SKILL")"
  # Both escapes change meaning across engines inside (or adjacent to) a class:
  # `[^\n]` is the two literal characters `\` and `n` in POSIX ERE, and `\s` is
  # a GNU extension. The published pattern must not carry either.
  if [[ "$re" == *'[^\n]'* ]]; then
    fail "published regex contains the [^\\n] bracket escape that breaks POSIX ERE"
  fi
  if [[ "$re" == *'\s'* ]]; then
    fail "published regex contains the GNU \\s extension"
  fi
}

@test "ADR-0036: the published example carries a provider-qualified model token" {
  # The model slot must carry the canonical provider/vendor/model token from
  # ADR-0036, not a bare display name. Assert the published example (and the
  # failure-mode template) open with a qualified token, and that no trace
  # example begins with a bare display name.
  assert_file_contains "$SKILL" "### ollama-cloud/deepseek-v4.1-flash delta re-review on $GOOD_SHA round 2: pass"
  assert_file_contains "$SKILL" "### anthropic/claude-sonnet-5 delta re-review on"
  # assert_file_contains takes fixed strings; use grep -E directly for the
  # token-shape assertion: `provider/vendor/...` immediately after `### ` and
  # before `delta re-review`.
  if ! LC_ALL=C grep -E -q '^### [a-z0-9-]+/[a-zA-Z0-9._-]+ delta re-review on [0-9a-f]{40}' "$SKILL"; then
    fail "no published example line begins with an ADR-0036 provider-qualified model token"
  fi
}

@test "SC-2: the capture-group contract is documented (model, SHA, round, verdict, rationale)" {
  assert_file_contains "$SKILL" "1 = model, 2 = commit SHA, 3 = round number"
  assert_file_contains "$SKILL" "4 = verdict"
}
