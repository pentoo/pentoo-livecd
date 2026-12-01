#!/bin/bash
# Run the pentoo-core-ci Dockerfile's emerge lines with --pretend in the
# pentoo-core image it builds on, with the portage tree and a pentoo-overlay
# checkout mounted at /var/db/repos as the build mounts them.  They have to
# resolve, add packages and reinstall none.  What they would compile depends
# on what the binhost has at the moment, so that only fails with --strict.
# Needs docker, the portage volume container and the network, no privileges.
#
#   docker create --name portage gentoo/portage
#   test-docker-core-ci.sh [--strict] OVERLAY [image]

# shellcheck disable=SC2329 # functions called through check
set -euo pipefail

strict=no
if [ "${1-}" = --strict ]; then
	strict=yes
	shift
fi
livecd=$(cd "$(dirname "$0")/.." && pwd)
overlay=$(realpath "${1:?usage: $0 [--strict] OVERLAY [image]}")
image=${2:-pentoolinux/pentoo-core:latest}
dockerfile=${livecd}/automation/docker/pentoo-core-ci/Dockerfile
failed=0

check() {
	local name=$1
	shift
	if "$@"; then
		echo "ok   ${name}"
	else
		echo "FAIL ${name}"
		failed=1
	fi
}

mapfile -t lines < <(grep -v '^[[:space:]]*#' "${dockerfile}" | grep 'emerge ' |
	sed -e 's/^[[:space:]]*//' -e 's/ && \\$//')
check "the Dockerfile has emerge lines" test "${#lines[@]}" -gt 0

# shellcheck disable=SC2016 # expanded in the container
script='
bash /var/db/repos/pentoo/pentoo/pentoo-core/files/pentoo-trust-helper > /tmp/trust.log 2>&1
bash -c "${1/emerge /emerge --pretend }" > /tmp/out 2>&1
echo "rc: $?"
sed "s/\x1b\[[0-9;]*m//g" /tmp/out
'
for line in "${lines[@]}"; do
	target=${line##* }
	echo "info ${line}"
	out=$(docker run --rm --volumes-from portage -v "${overlay}":/var/db/repos/pentoo:ro \
		--entrypoint /bin/bash "${image}" -c "${script}" sh "${line/--quiet /}" 2>&1)
	merges=$(printf '%s\n' "${out}" | grep -E '^\[(ebuild|binary) ' || true)
	reinstalls=$(printf '%s\n' "${merges}" | grep -E '^\[[a-z]+ +[^]]*R' | sed -E 's/^\[[^]]*\] *([^ ]+).*/\1/' || true)
	compiles=$(printf '%s\n' "${merges}" | grep '^\[ebuild ' | sed -E 's/^\[[^]]*\] *([^ ]+).*/\1/' |
		grep -vE '^(virtual|acct-user|acct-group|pentoo)/' || true)
	echo "info ${target}: $(printf '%s\n' "${merges}" | grep -c '^\[binary ' || true) binpkgs," \
		"$(printf '%s\n' "${merges}" | grep -c '^\[ebuild ' || true) from ebuilds"
	check "${target}: resolves" grep -qx 'rc: 0' <<< "${out}"
	grep -qx 'rc: 0' <<< "${out}" || printf '%s\n' "${out}" | tail -n 40 | sed 's/^/     /'
	check "${target}: adds packages" test -n "${merges}"
	check "${target}: reinstalls nothing${reinstalls:+ ($(wc -l <<< "${reinstalls}"): $(paste -sd ' ' <<< "${reinstalls}"))}" test -z "${reinstalls}"
	if [ "${strict}" = yes ]; then
		check "${target}: compiles nothing${compiles:+ ($(wc -l <<< "${compiles}"): $(paste -sd ' ' <<< "${compiles}"))}" test -z "${compiles}"
	elif [ -n "${compiles}" ]; then
		echo "warn ${target}: would compile $(wc -l <<< "${compiles}"): $(paste -sd ' ' <<< "${compiles}")"
	fi
done

exit "${failed}"
