#!/bin/bash
# Delete a GitHub repo's branches whose pull request was merged.  A branch
# stays if it is protected, has commits its merged pull request didn't have, or
# is the head or base of an open pull request.  Needs gh.
#
# usage: delete-merged-branches.sh [-n] [-w SHA] OWNER/REPO
#   -n      only say what would be deleted
#   -w SHA  first wait up to 90 seconds for the pull request with this head
#           commit to be merged
set -euo pipefail

usage() {
	echo "usage: ${0##*/} [-n] [-w SHA] OWNER/REPO" >&2
	exit 2
}

dry_run=
wait_sha=
while getopts nw: opt; do
	case "${opt}" in
		n) dry_run=1 ;;
		w) wait_sha=${OPTARG} ;;
		*) usage ;;
	esac
done
shift $((OPTIND - 1))
[ "$#" = 1 ] || usage
repo=$1

if [ -n "${wait_sha}" ]; then
	for ((i = 0; i < 9; i++)); do
		merged=$(SHA=${wait_sha} gh api "repos/${repo}/commits/${wait_sha}/pulls" \
			--jq 'map(select(.merged_at and .head.sha == env.SHA)) | length') || merged=0
		[ "${merged}" = 0 ] || break
		sleep "${POLL_SECONDS:-10}"
	done
fi

status=0
branches=$(gh api --paginate "repos/${repo}/branches?protected=false&per_page=100" --jq '.[] | "\(.commit.sha) \(.name)"')
while read -r sha branch; do
	[ -n "${branch}" ] || continue
	name=$(jq -rn --arg b "${branch}" '$b | @uri')
	merged=$(SHA=${sha} gh api "repos/${repo}/pulls?state=all&per_page=100&head=${repo%%/*}:${name}" \
		--jq 'if any(.state == "open") then "" else map(select(.merged_at and .head.sha == env.SHA))[0].number // "" end')
	[ -n "${merged}" ] || { echo "keep ${branch}"; continue; }
	based=$(gh api "repos/${repo}/pulls?state=open&base=${name}" --jq length)
	[ "${based}" = 0 ] || { echo "keep ${branch}: an open pull request is based on it"; continue; }
	echo "delete ${branch}, merged in #${merged}"
	[ -z "${dry_run}" ] || continue
	gh api -X DELETE "repos/${repo}/git/refs/heads/${name}" || status=1
done <<< "${branches}"
exit "${status}"
