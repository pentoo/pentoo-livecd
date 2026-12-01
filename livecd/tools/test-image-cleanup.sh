#!/bin/bash
# Check that no image we publish keeps /etc/portage/gnupg.  getuto puts a
# private local trust key and its passphrase there, which has to be made on
# each install, not shipped in a stage, an iso or a docker image.  Generates
# the spec for every target with specs/build_spec.sh and checks that its
# stage4/rm or livecd/rm list removes the keyring, and that every Dockerfile
# that runs commands removes it too.  Those Dockerfiles must also empty every
# binpkg location with eclean-pkg rather than rm, which would miss the
# binrepos.conf locations, and install from the binhost.  No fsscript may
# remove DISTDIR or PKGDIR: catalyst bind-mounts the host's distfiles and
# package cache there, so that wipes the binhost's whole cache.  Needs no root.
#
# usage: test-image-cleanup.sh

# shellcheck disable=SC2329 # functions called through check and trap
set -euo pipefail

livecd=$(cd "$(dirname "$0")/.." && pwd)
root=$(mktemp -d)
trap 'rm -rf "${root}"' EXIT
sed -e "s#/usr/src/pentoo/pentoo-livecd/livecd/specs/#${livecd}/specs/#g" \
	-e "s#/catalyst/builds/#${root}/catalyst/builds/#g" \
	"${livecd}/specs/build_spec.sh" > "${root}/build_spec.sh"
# the stage4 and stage4-seed targets look for the tarball they start from
mkdir -p "${root}/catalyst/builds/hardened"
touch "${root}/catalyst/builds/hardened/stage"{3,4}"-amd64-$(date +%Y).0.tar.zstd"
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

# $1 spec file, $2 the option holding the list of paths catalyst removes
removes_keyring() {
	grep "^$2: " "$1" | tr ' ' '\n' | grep -qx /etc/portage/gnupg
}

for target in stage4 stage4-seed stage4-pentoo stage4-pentoo-full stage4-pentoo-core stage4-docker \
	binpkg-update-seed binpkg-update livecd-stage2 livecd-stage2-full livecd-stage2-core; do
	bash "${root}/build_spec.sh" amd64 hardened "${target}" > "${root}/${target}.spec" 2> /dev/null
	case ${target} in
		livecd-*) option=livecd/rm ;;
		*) option=stage4/rm ;;
	esac
	check "${target}: ${option} removes /etc/portage/gnupg" removes_keyring "${root}/${target}.spec" "${option}"
done

# shellcheck disable=SC1003,SC2016 # the Dockerfile line, verbatim
eclean_line='mkdir -p "$(portageq pkgdir)" && ROOT=/var/empty eclean-pkg --deep && \'
# shellcheck disable=SC1003,SC2016 # the Dockerfile line, verbatim
trust_line='if [ -f "${helper}" ]; then bash "${helper}"; fi && \'
# $1 Dockerfile: the trust helper runs before the first emerge
trusts_before_emerge() {
	local trust first_emerge
	trust=$(grep -nxF "  ${trust_line}" "$1" | head -n 1 | cut -d: -f1)
	first_emerge=$(grep -n 'emerge ' "$1" | grep -v ':[[:space:]]*#' | head -n 1 | cut -d: -f1)
	[ -n "${trust}" ] && [ -n "${first_emerge}" ] && [ "${trust}" -lt "${first_emerge}" ]
}
# $1 Dockerfile: no rm of PKGDIR or the binhost caches, in any form
leaves_binpkgs_to_eclean() {
	! grep -v '^[[:space:]]*#' "$1" | grep -qE 'rm -rf[^&]*(binpkgs|PKGDIR|/var/cache/binhost)'
}
# $1 Dockerfile: the emerges that can install something use the binhost
uses_binhost() {
	local emerges
	emerges=$(grep -v '^[[:space:]]*#' "$1" | grep -E '(^|[[:space:]])emerge ' | grep -vE -- '--deselect|--depclean')
	! grep -v '^[[:space:]]*#' "$1" | grep -qE -- '(^|[^-])-getbinpkg|--getbinpkg(=| )n|--usepkg(=| )n' &&
		! printf '%s\n' "${emerges}" | grep -vq -- '--getbinpkg=y'
}

for dockerfile in "${livecd}"/automation/docker/*/Dockerfile; do
	image=${dockerfile%/Dockerfile}
	grep -q '^RUN ' "${dockerfile}" || continue
	check "docker ${image##*/}: removes /etc/portage/gnupg" grep -q 'rm -rf .*/etc/portage/gnupg' "${dockerfile}"
	check "docker ${image##*/}: empties every binpkg location with eclean-pkg" \
		grep -qxF "  ${eclean_line}" "${dockerfile}"
	check "docker ${image##*/}: doesn't rm binpkg locations itself" leaves_binpkgs_to_eclean "${dockerfile}"
	if grep -v '^[[:space:]]*#' "${dockerfile}" | grep -q 'emerge '; then
		check "docker ${image##*/}: trusts the binhost keys before it emerges" trusts_before_emerge "${dockerfile}"
		check "docker ${image##*/}: installs from the binhost" uses_binhost "${dockerfile}"
	fi
done

# $1 fsscript: no rm of DISTDIR, PKGDIR or their usual paths
leaves_host_caches() {
	! grep -v '^[[:space:]]*#' "$1" | grep -qE 'rm -[a-z]*[^&|;]*(DISTDIR|PKGDIR|/var/cache/(binpkgs|distfiles))'
}

for fsscript in "${livecd}"/specs/fsscripts/*.sh; do
	check "fsscript ${fsscript##*/}: leaves the bind-mounted distfiles and package cache alone" \
		leaves_host_caches "${fsscript}"
done

exit "${failed}"
