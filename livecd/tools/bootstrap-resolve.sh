#!/bin/bash
# Pretend-resolve the stage4-seed update, stage1's build into its own root or
# the stage3 @system build the way catalyst runs them, without root and without
# catalyst.  emerge runs in a private user and mount namespace whose
# /etc/portage holds the stage's profile and livecd/portage, whose /var/db/pkg
# is the seed's vdb (empty unless -v is given) and whose binpkgs are the given
# pkgcache, both mounted read-only.
#
# usage: bootstrap-resolve.sh [-o overlay] [-g gentoo] [-p pkgdir] [-v vdb] [-s cat/pkg:version]... [-a arch] stage4-seed|stage1|stage3
#   -o  pentoo overlay checkout (default: the installed pentoo repo)
#   -g  gentoo repo (default: the installed gentoo repo)
#   -p  binpkgs to offer, e.g. /catalyst/packages/amd64_23.0s-hardened-bootstrap
#   -v  the seed's var/db/pkg, unpacked from the stage4 (stage4-seed), stage4-seed
#       (stage1) or stage2 (stage3) tarball
#   -s  show the seed as having this older version of a package installed, to see
#       what a new version in the tree sets off
#   -a  amd64 (default) or x86
#
# Exits with emerge's status.
set -euo pipefail

usage() {
	sed -n '/^# usage:/,/^#$/s/^# //p' "$0" >&2
	exit 2
}

livecd=$(cd "$(dirname "$0")/.." && pwd)
overlay=
gentoo=
pkgdir=
vdb=
older=()
arch=amd64
while getopts o:g:p:v:s:a:h opt; do
	case ${opt} in
		o) overlay=$(realpath "${OPTARG}") ;;
		g) gentoo=$(realpath "${OPTARG}") ;;
		p) pkgdir=$(realpath "${OPTARG}") ;;
		v) vdb=$(realpath "${OPTARG}") ;;
		s) older+=("${OPTARG}") ;;
		a) arch=${OPTARG} ;;
		*) usage ;;
	esac
done
shift $((OPTIND - 1))
[ $# -eq 1 ] || usage
: "${overlay:=$(portageq get_repo_path / pentoo)}"
: "${gentoo:=$(portageq get_repo_path / gentoo)}"

stage=$1
profile=${overlay}/profiles/pentoo/hardened/linux/${arch}/23.0/split-usr
case ${stage} in
	stage4-seed)
		read -r -a packages < <(sed -n '/^\tstage4-seed)$/,/;;/s/^\t\techo "stage4\/packages: \(.*\)"$/\1/p' "${livecd}/specs/build_spec.sh")
		[ ${#packages[@]} -gt 0 ] || { echo "no stage4-seed packages in build_spec.sh" >&2; exit 2; }
		args=(--usepkg --buildpkg --binpkg-respect-use=y --newuse "${packages[@]}")
		;;
	stage1)
		profile+=/bootstrap
		args=(--usepkg --buildpkg --binpkg-respect-use=y --newuse --implicit-system-deps=n --oneshot)
		;;
	stage3)
		profile+=/bootstrap
		args=(--usepkg --buildpkg --binpkg-respect-use=y --newuse -e --update --deep --with-bdeps=y @system)
		;;
	*) usage ;;
esac
[ -d "${profile}" ] || { echo "no such profile: ${profile}" >&2; exit 2; }
[ ${#older[@]} -eq 0 ] || [ -n "${vdb}" ] || { echo "-s needs -v" >&2; exit 2; }

work=$(mktemp -d "${TMPDIR:-/tmp}/bootstrap-resolve.XXXXXX")
trap 'rm -rf "${work}"' EXIT
mkdir -p "${work}"/{portage/repos.conf,vdb,pkgs,edb,lib,root}
if [ ${#older[@]} -gt 0 ]; then
	cp -a --reflink=auto "${vdb}/." "${work}/vdb/"
	vdb=${work}/vdb
	for old in "${older[@]}"; do
		cp=${old%%:*} version=${old##*:}
		pn=${cp#*/}
		installed=
		for d in "${vdb}/${cp}"-[0-9]*; do
			[ ! -d "${d}" ] || installed=${d}
		done
		[ -n "${installed}" ] || { echo "not installed in the seed: ${cp}" >&2; exit 2; }
		[ "${installed}" != "${vdb}/${cp}-${version}" ] || { echo "the seed already has ${cp}-${version}" >&2; exit 2; }
		mv "${installed}" "${vdb}/${cp}-${version}"
		mv "${vdb}/${cp}-${version}/${installed##*/}.ebuild" "${vdb}/${cp}-${version}/${pn}-${version}.ebuild"
		echo "${pn}-${version}" > "${vdb}/${cp}-${version}/PF"
	done
fi
cp -r "${livecd}/portage/profile" "${work}/portage/profile"
ln -s "${profile}" "${work}/portage/make.profile"
cat > "${work}/portage/repos.conf/repos.conf" <<EOF
[DEFAULT]
main-repo = gentoo
[gentoo]
location = ${gentoo}
[pentoo]
location = ${overlay}
EOF
cat > "${work}/portage/make.conf" <<EOF
ACCEPT_LICENSE="Intel-SDP NVIDIA-CUDA"
FEATURES="-news -getbinpkg"
PORTAGE_BINHOST=""
PORTAGE_NICENESS="19"
PKGDIR="${work}/pkgs"
EOF
[ "${stage}" = stage3 ] || echo 'USE="bindist"' >> "${work}/portage/make.conf"

# a user namespace that maps only root would cost real root its access to
# files owned by anyone else, such as repos owned by portage
if [ "$(id -u)" -eq 0 ]; then
	ns=(unshare --mount)
else
	ns=(unshare --map-root-user --mount)
fi

# shellcheck disable=SC2016
"${ns[@]}" bash -euc '
	work=$1 vdb=$2 pkgdir=$3 stage=$4
	shift 4
	ro_bind() {
		mount --bind "$1" "$2"
		mount -o remount,bind,ro "$2"
	}
	mount --bind "${work}/portage" /etc/portage
	mount --bind "${work}/edb" /var/cache/edb
	mount --bind "${work}/lib" /var/lib/portage
	ro_bind "${vdb:-${work}/vdb}" /var/db/pkg
	ro_bind "${pkgdir:-${work}/pkgs}" "${work}/pkgs"
	root=/
	if [ "${stage}" = stage1 ]; then
		# what catalyst/targets/stage1/build.py and chroot.sh do
		packages=$(python3 -c "
import os, portage
from portage.dep import dep_getkey
from portage.util import grabfile_package, stack_lists
scan = lambda n: stack_lists([grabfile_package(os.path.join(p, n)) for p in portage.settings.profiles], incremental=1)
build = scan(\"packages.build\")
for p in scan(\"packages\"):
    if dep_getkey(p) in build:
        build[build.index(dep_getkey(p))] = str(p).lstrip(\"*\")
print(*build)")
		echo "USE=\"-* build bindist $(portageq envvar BOOTSTRAP_USE)\"" >> /etc/portage/make.conf
		root=${work}/root
		# shellcheck disable=SC2086 # a list of atoms
		set -- "$@" ${packages}
	fi
	# unprivileged runs map only root, so portage cannot chown to its own user
	ROOT=${root} PORTAGE_USERNAME=root PORTAGE_GRPNAME=root \
		exec emerge --pretend --backtrack=99 --verbose-conflicts "$@"
' bootstrap-resolve "${work}" "${vdb}" "${pkgdir}" "${stage}" "${args[@]}"
