#!/usr/bin/env bash
# shellcheck disable=SC2154

load "test_helper/common"

setup() {
  common_setup

  SUBSTANCE_DIR=$(readlink -f "$BATS_TEST_DIRNAME/..")
  MARKETPLACE="$SUBSTANCE_DIR/.claude-plugin/marketplace.json"
  PLUGIN="$SUBSTANCE_DIR/claude-plugin/.claude-plugin/plugin.json"
}

marketplace_lists_plugin() { #@test
  run jq -e . "$MARKETPLACE"
  assert_success

  run jq -r '.plugins | length' "$MARKETPLACE"
  assert_output 1

  local plugin_name
  plugin_name=$(jq -r '.name' "$PLUGIN")
  run jq -r '.plugins[0].name' "$MARKETPLACE"
  assert_output "$plugin_name"

  run jq -r '.plugins[0].source' "$MARKETPLACE"
  assert_output "./claude-plugin"

  [[ -f "$PLUGIN" ]]
}

no_version_pinned() { #@test
  run jq -e 'has("version") or any(.plugins[]; has("version"))' "$MARKETPLACE"
  assert_output false

  run jq -e 'has("version")' "$PLUGIN"
  assert_output false
}

skill_names_match_folders() { #@test
  local skill_md folder line name found
  for skill_md in "$SUBSTANCE_DIR"/claude-plugin/skills/*/SKILL.md; do
    folder=$(basename "$(dirname "$skill_md")")
    name=
    found=0
    # Read the frontmatter only: the lines between the opening and closing ---.
    while IFS= read -r line; do
      if [[ $line == "---" ]]; then
        if ((found)); then
          break
        fi
        found=1
        continue
      fi
      if [[ $line == name:* ]]; then
        name=$(sed -e 's/^name:[[:space:]]*//' -e 's/[[:space:]]*$//' -e 's/^"\(.*\)"$/\1/' <<<"$line")
      fi
    done <"$skill_md"

    if [[ $name != "$folder" ]]; then
      echo "$skill_md: frontmatter name '$name' != folder '$folder'" >&2
      return 1
    fi
  done
}

# Claude Code substitutes every declared `$name` in a skill body, and an omitted
# argument becomes an empty string, so each argument may appear as `$name` only
# once: in the "Values received" list, where an empty value reads as "not given".
skill_arguments_only_in_values_received() { #@test
  local skill_md args name matches
  local header='Values received for this invocation (an empty value means the argument was not given):'
  for skill_md in "$SUBSTANCE_DIR"/claude-plugin/skills/*/SKILL.md; do
    args=$(sed -n 's/^arguments:[[:space:]]*\[\(.*\)\][[:space:]]*$/\1/p' "$skill_md" | tr ',' ' ')
    if [[ -z ${args// /} ]]; then
      continue
    fi

    if ! grep -qxF -- "$header" "$skill_md"; then
      echo "$skill_md: declares arguments but has no 'Values received' list" >&2
      return 1
    fi

    for name in $args; do
      matches=$(grep -nE "\\\$\\{?${name}([^A-Za-z0-9_]|\$)" "$skill_md" || true)
      if [[ $matches != *":- $name: \$$name" || $(wc -l <<<"$matches") -ne 1 ]]; then
        echo "$skill_md: \$$name must appear exactly once, as '- $name: \$$name'; found:" >&2
        echo "${matches:-<none>}" >&2
        return 1
      fi
    done
  done
}

# Claude Code substitutes variables only in the body of SKILL.md. In a reference
# file they stay literal, so script commands must stay in SKILL.md.
reference_files_have_no_skill_substitutions() { #@test
  local file matches failed=0
  for file in "$SUBSTANCE_DIR"/claude-plugin/skills/*/references/*.md; do
    # Without any references/ folder the glob stays literal.
    [[ -e $file ]] || continue
    # shellcheck disable=SC2016
    matches=$(grep -nF -e 'CLAUDE_SKILL_DIR' -e '$ARGUMENTS' -e 'scripts/' -- "$file" || true)
    if [[ -n $matches ]]; then
      echo "$file: must not contain CLAUDE_SKILL_DIR, \$ARGUMENTS or scripts/; found:" >&2
      echo "$matches" >&2
      failed=1
    fi
  done
  ((failed == 0))
}

reference_files_are_linked() { #@test
  local skill_md skill_dir ref file link failed=0
  for skill_md in "$SUBSTANCE_DIR"/claude-plugin/skills/*/SKILL.md; do
    skill_dir=$(dirname "$skill_md")

    while IFS= read -r ref; do
      if [[ -n $ref && ! -f $skill_dir/$ref ]]; then
        echo "$skill_md: mentions $ref, which does not exist" >&2
        failed=1
      fi
    done < <(grep -oE 'references/[A-Za-z0-9._-]+\.md' "$skill_md" | sort -u)

    for file in "$skill_dir"/references/*; do
      [[ -e $file ]] || continue
      link="\${CLAUDE_SKILL_DIR}/references/$(basename "$file")"
      if ! grep -qF -- "$link" "$skill_md"; then
        echo "$file: not mentioned in $skill_md as $link" >&2
        failed=1
      fi
    done
  done
  ((failed == 0))
}
