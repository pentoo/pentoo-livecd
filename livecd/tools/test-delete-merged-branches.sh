#!/bin/bash
# Check delete-merged-branches.sh against a stub gh that serves hand-written
# API answers through the real jq, so it needs jq but no network and no token.
#
# usage: test-delete-merged-branches.sh

# shellcheck disable=SC2329 # functions called through check
set -euo pipefail

script=$(cd "$(dirname "$0")" && pwd)/delete-merged-branches.sh
root=$(mktemp -d)
trap 'rm -rf "${root}"' EXIT
mkdir "${root}/bin" "${root}/api"
cat > "${root}/bin/gh" <<'EOF'
#!/bin/bash
[ "$1" = api ] || exit 1
shift
method=GET jq=.
while [ "$#" -gt 0 ]; do
	case "$1" in
		-X) method=$2; shift ;;
		--jq) jq=$2; shift ;;
		--paginate) ;;
		*) path=$1 ;;
	esac
	shift
done
if [ "${method}" = DELETE ]; then
	echo "${path}" >> "${STUB}/deleted"
	[ ! -e "${STUB}/delete-fails" ]
	exit
fi
file=${STUB}/api/$(printf '%s' "${path}" | tr '/?&' '___')
[ -e "${file}" ] || { echo '[]' | jq -r "${jq}"; exit; }
jq -r "${jq}" "${file}"
EOF
chmod 755 "${root}/bin/gh"
export STUB=${root} PATH=${root}/bin:${PATH} POLL_SECONDS=0

answer() {
	printf '%s\n' "$2" > "${root}/api/$(printf '%s' "$1" | tr '/?&' '___')"
}

pulls() {
	answer "repos/o/r/pulls?state=all&per_page=100&head=o:$1" "$2"
}

failed=0
check() {
	local name=$1
	shift
	if "$@" > "${root}/log" 2>&1; then
		echo "ok   ${name}"
	else
		echo "FAIL ${name}"
		sed 's/^/     /' "${root}/log"
		failed=1
	fi
}

deleted() {
	grep -qxF "repos/o/r/git/refs/heads/$1" "${root}/deleted" 2> /dev/null
}

kept() {
	! deleted "$1"
}

answer 'repos/o/r/branches?protected=false&per_page=100' '[
	{"name": "merged", "commit": {"sha": "a1"}},
	{"name": "topic/a+b", "commit": {"sha": "a2"}},
	{"name": "newer", "commit": {"sha": "b2"}},
	{"name": "closed", "commit": {"sha": "c1"}},
	{"name": "reopened", "commit": {"sha": "d1"}},
	{"name": "base", "commit": {"sha": "e1"}},
	{"name": "no-pr", "commit": {"sha": "f1"}}]'
pulls merged '[{"number": 1, "state": "closed", "merged_at": "x", "head": {"sha": "a1"}}]'
pulls topic%2Fa%2Bb '[{"number": 2, "state": "closed", "merged_at": "x", "head": {"sha": "a2"}}]'
pulls newer '[{"number": 3, "state": "closed", "merged_at": "x", "head": {"sha": "b1"}}]'
pulls closed '[{"number": 4, "state": "closed", "merged_at": null, "head": {"sha": "c1"}}]'
pulls reopened '[{"number": 6, "state": "open", "merged_at": null, "head": {"sha": "d1"}},
	{"number": 5, "state": "closed", "merged_at": "x", "head": {"sha": "d1"}}]'
pulls base '[{"number": 7, "state": "closed", "merged_at": "x", "head": {"sha": "e1"}}]'
answer 'repos/o/r/pulls?state=open&base=base' '[{"number": 8}]'

"${script}" -n o/r > "${root}/out"
check "-n deletes nothing" test ! -e "${root}/deleted"
check "-n says what it would delete" grep -qx 'delete merged, merged in #1' "${root}/out"

check "a run succeeds" "${script}" o/r
check "a merged branch is deleted" deleted merged
check "a branch name is escaped" deleted topic%2Fa%2Bb
check "a branch with newer commits is kept" kept newer
check "a branch whose pull request was closed unmerged is kept" kept closed
check "a branch with an open pull request is kept" kept reopened
check "the base of an open pull request is kept" kept base
check "a branch without a pull request is kept" kept no-pr
check "nothing else is deleted" test "$(wc -l < "${root}/deleted")" = 2

answer repos/o/r/commits/a1/pulls '[{"merged_at": "x", "head": {"sha": "a1"}}]'
rm "${root}/deleted"
check "-w with a merged pull request succeeds" "${script}" -w a1 o/r
check "-w deletes the merged branch" deleted merged
check "-w gives up on an unmerged pull request" "${script}" -w c1 o/r

fails() {
	! "$@"
}
touch "${root}/delete-fails"
check "a failed delete fails the run" fails "${script}" o/r

exit "${failed}"
