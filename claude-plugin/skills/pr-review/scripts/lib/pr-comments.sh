# Comment fetching and label matching shared by the pr-review scripts. Sourced,
# not executed. `followup` links a posted comment to its finding by the rule in
# `label_of`, so the posting scripts must use the same one.

# jq definitions, to be put in front of a jq program. `first_para` and
# `label_of` take an object with a `.body` string.
# shellcheck disable=SC2016,SC2034
_pr_comments_jq_defs='
def norm: gsub("\r"; "");
def first_para: (.body | norm | split("\n\n") | .[0] // "");
def label_of:
  first_para as $p
  | if ($p | test("^This is change request \\[[A-Za-z0-9]+\\]\\.$"))
    then ($p | capture("^This is change request \\[(?<l>[A-Za-z0-9]+)\\]\\.$") | .l)
    else null
    end;
'

# _gh_api_paginated ENDPOINT STDERR_FILE
# Prints all pages of a list endpoint as one JSON array. Returns 1 on failure,
# with the reason in STDERR_FILE. Redirect the result to a file and give it to
# jq as a file: it can exceed the argument size limit.
_gh_api_paginated() {
  local endpoint=$1 stderr_file=$2
  local raw

  if ! raw=$(gh api "$endpoint" --paginate --slurp 2>"$stderr_file"); then
    return 1
  fi

  jq 'flatten(1)' <<<"$raw" 2>"$stderr_file"
}

# _one_line FILE: print FILE's contents as a single line.
_one_line() {
  tr '\r\n' '  ' <"$1" | sed -e 's/[[:space:]]*$//'
}
