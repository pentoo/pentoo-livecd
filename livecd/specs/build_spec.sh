#!/bin/bash
#input arch (x86 or amd64)($1), profile ($2) and stage ($3), output working spec

set -e

#could change .0 to %q
VERSION_STAMP=$(date +%Y.0)
if [ "${1}" = "x86" ]; then
  arch="x86"
  subarch="pentium-m"
  profile_arch="x86_23.0s"
  label_arch="x86"
elif [ "${1}" = "amd64" ]; then
  arch="x86_64"
  subarch="${1}"
  profile_arch="amd64_23.0s"
  label_arch="amd64"
fi
if [ "${2}" != "hardened" ]; then
  printf "only hardened is supported at this time\n"
  exit 1
fi
profile="hardened"
target="${3}"

if [ "${target}" = stage4-pentoo ]
then
	echo "version_stamp: pentoo-${VERSION_STAMP}"
elif [ "${target}" = stage4-pentoo-full ]
then
	echo "version_stamp: pentoo-full-${VERSION_STAMP}"
elif [ "${target}" = stage4-pentoo-core ]
then
	echo "version_stamp: pentoo-core-${VERSION_STAMP}"
elif [ "${target}" = stage4-docker ]
then
	echo "version_stamp: docker-${VERSION_STAMP}"
elif [ "${target}" = stage4-seed ]
then
	echo "version_stamp: seed-${VERSION_STAMP}"
elif [[ ${target} = binpkg-update* ]]
then
	echo "version_stamp: binpkg-update-${VERSION_STAMP}"
elif [ "${target}" = "livecd-stage2-full" ]
then
	echo "version_stamp: full-${VERSION_STAMP}"
elif [ "${target}" = "livecd-stage2-core" ]
then
	echo "version_stamp: core-${VERSION_STAMP}"
else
	echo "version_stamp: ${VERSION_STAMP}"
fi

RC=p$(date "+%Y%m%d")
#RC="r1"


echo "rel_type: ${profile}"
#echo "snapshot: latest.squashfs"
echo "snapshot_treeish: latest"
#echo "portage_overlay: /var/db/repos/pentoo"
echo "repos: /var/db/repos/pentoo"
echo "portage_confdir: /usr/src/pentoo/pentoo-livecd/livecd/portage"
#if [ "${target}" = "stage4-docker" ]; then
#  echo "compression_mode: pixz"
#else
#  echo "compression_mode: squashfs_zstd"
#fi
#echo "compressor_options: None"
echo "compression_mode: zstd"
compressed_extension="tar.zstd"
echo "keep_repos: pentoo"

#pkgcache_path
case ${target} in
	stage1)
		echo "pkgcache_path: /catalyst/packages/${profile_arch}-${profile}-bootstrap/${target}"
		;;
	stage2|stage3)
		echo "pkgcache_path: /catalyst/packages/${profile_arch}-${profile}-bootstrap"
		;;
	stage4|stage4-seed|stage4-pentoo|stage4-pentoo-core|stage4-pentoo-full|stage4-docker|binpkg-update-seed|binpkg-update|livecd-stage2-core|livecd-stage2|livecd-stage2-full)
		echo "pkgcache_path: /catalyst/packages/${profile_arch}-${profile}"
		;;
esac

case ${target} in
	stage1)
		echo "source_subpath: ${profile}/stage4-${subarch}-seed-${VERSION_STAMP}.${compressed_extension}"
		;;
	stage4-seed)
    ## let's run in circles
    if [ -f "/catalyst/builds/${profile}/stage4-${subarch}-${VERSION_STAMP}.${compressed_extension}" ]; then
      echo "source_subpath: ${profile}/stage4-${subarch}-${VERSION_STAMP}.${compressed_extension}"
    elif [ -f "/catalyst/builds/${profile}/stage4-${subarch}-$(( "$(date +%Y)" - 1 )).0.${compressed_extension}" ]; then
      #migrate to new version stamp by using a old version stamp
      echo "source_subpath: ${profile}/stage4-${subarch}-$(( "$(date +%Y)" - 1 )).0.${compressed_extension}"
    else
      printf "Unable to find a source path\n"
      exit 1
    fi
		;;
	stage2)
		echo "source_subpath: ${profile}/stage1-${subarch}-${VERSION_STAMP}.${compressed_extension}"
		;;
	stage3)
		echo "source_subpath: ${profile}/stage2-${subarch}-${VERSION_STAMP}.${compressed_extension}"
		;;
	stage4)
		if [ -f "/catalyst/builds/${profile}/stage3-${subarch}-${VERSION_STAMP}.${compressed_extension}" ]; then
			echo "source_subpath: ${profile}/stage3-${subarch}-${VERSION_STAMP}.${compressed_extension}"
		elif [ -f "/catalyst/builds/${profile}/stage3-${subarch}-$(( "$(date +%Y)" - 1 )).0.${compressed_extension}" ]; then
			echo "source_subpath: ${profile}/stage3-${subarch}-$(( "$(date +%Y)" - 1 )).0.${compressed_extension}"
		elif [ -f "/catalyst/builds/${profile}/stage4-${subarch}-${VERSION_STAMP}.${compressed_extension}" ]; then
			echo "source_subpath: ${profile}/stage4-${subarch}-${VERSION_STAMP}.${compressed_extension}"
		elif [ -f "/catalyst/builds/${profile}/stage4-${subarch}-$(( "$(date +%Y)" - 1 )).0.${compressed_extension}" ]; then
			echo "source_subpath: ${profile}/stage4-${subarch}-$(( "$(date +%Y)" - 1 )).0.${compressed_extension}"
		else
			printf "Unable to find a source path\n"
			exit 1
		fi
		;;
	stage4-pentoo*)
		echo "source_subpath: ${profile}/stage4-${subarch}-${VERSION_STAMP}.${compressed_extension}"
		;;
	stage4-docker)
		echo "source_subpath: ${profile}/stage4-${subarch}-pentoo-core-${VERSION_STAMP}.${compressed_extension}"
		;;
	binpkg-update-seed)
		echo "source_subpath: ${profile}/stage4-${subarch}-pentoo-full-${VERSION_STAMP}.${compressed_extension}"
		;;
	binpkg-update)
		#this might be really dangerous but to avoid remaking the same fixes over and over
		#I'm going to seed binpkg-update with binpkg-update :-)
		echo "source_subpath: ${profile}/stage4-${subarch}-binpkg-update-${VERSION_STAMP}.${compressed_extension}"
		;;
	livecd-stage2-core)
		echo "source_subpath: ${profile}/stage4-${subarch}-pentoo-core-${VERSION_STAMP}.${compressed_extension}"
		if [ -n "${RC}" ]; then
			echo "livecd/iso: /catalyst/release/Pentoo_Core_${label_arch}_${profile}/pentoo-core-${label_arch}-${profile}-${VERSION_STAMP}_${RC}.iso"
			echo "livecd/volid: Pentoo Linux Core ${arch} ${VERSION_STAMP} ${RC:0:5}"
		else
			echo "livecd/iso: /catalyst/release/Pentoo_Core_${label_arch}_${profile}/pentoo-core-${label_arch}-${profile}-${VERSION_STAMP}.iso"
			echo "livecd/volid: Pentoo Linux Core ${arch} ${VERSION_STAMP}"
		fi
		#echo "livecd/depclean: no"
		;;
	livecd-stage2)
		echo "source_subpath: ${profile}/stage4-${subarch}-pentoo-${VERSION_STAMP}.${compressed_extension}"
		if [ -n "${RC}" ]; then
      echo "livecd/iso: /catalyst/release/Pentoo_${label_arch}_${profile}/pentoo-${label_arch}-${profile}-${VERSION_STAMP}_${RC}.iso"
			echo "livecd/volid: Pentoo Linux ${arch} ${VERSION_STAMP} ${RC:0:5}"
		else
      echo "livecd/iso: /catalyst/release/Pentoo_${label_arch}_${profile}/pentoo-${label_arch}-${profile}-${VERSION_STAMP}.iso"
			echo "livecd/volid: Pentoo Linux ${arch} ${VERSION_STAMP}"
		fi
		;;
	livecd-stage2-full)
		echo "source_subpath: ${profile}/stage4-${subarch}-pentoo-full-${VERSION_STAMP}.${compressed_extension}"
		if [ -n "${RC}" ]; then
			echo "livecd/iso: /catalyst/release/Pentoo_Full_${label_arch}_${profile}/pentoo-full-${label_arch}-${profile}-${VERSION_STAMP}_${RC}.iso"
			echo "livecd/volid: Pentoo Linux Full ${arch} ${VERSION_STAMP} ${RC:0:5}"
		else
			echo "livecd/iso: /catalyst/release/Pentoo_Full_${label_arch}_${profile}/pentoo-full-${label_arch}-${profile}-${VERSION_STAMP}.iso"
			echo "livecd/volid: Pentoo Linux Full ${arch} ${VERSION_STAMP}"
		fi
		echo "livecd/depclean: no"
		;;
esac

if [ "${target}" = "livecd-stage2" ] || [ "${target}" = "livecd-stage2-full" ] || [ "${target}" = "livecd-stage2-core" ]
then
  echo -e "\n# This option is the full path and filename to a kernel .config file that is"
  echo "# used by genkernel to compile the kernel this label applies to."
  echo "boot/kernel/pentoo/config: /var/db/repos/pentoo/sys-kernel/pentoo-sources/files/config-${label_arch}-latest"

  echo -e "\n# This allows the optional directory containing the output packages for kernel"
  echo "# builds.  Mainly used as a way for different spec files to access the same"
  echo "# cache directory.  Default behavior is for this location to be autogenerated"
  echo "# by catalyst based on the spec file."
  echo "kerncache_path: /catalyst/kerncache/${label_arch}-${profile}"

  #echo "livecd/fsops: -comp xz -Xbcj x86 -b 1048576 -no-recovery -noappend -Xdict-size 1048576"
  echo "livecd/fsops: --compressor zstd --comp-extra level=22 -b 1048576 -j 32 --force"

  echo -e "\n# This is a set of arguments that will be passed to genkernel for all kernels"
  echo "# defined in this target.  It is useful for passing arguments to genkernel that"
  echo "# are not otherwise available via the livecd-stage2 spec file."
  echo "livecd/gk_mainargs: --compress-initramfs-type=zstd --no-dmraid --gpg --luks --lvm --mdadm --btrfs --e2fsprogs --no-module-rebuild --kernel-localversion=UNSET --no-microcode --no-microcode-initramfs --b2sum --no-zfs --save-config"
fi

#if [ "${target}" = "livecd-stage2" ] || [ "${target}" = "livecd-stage2-full" ];
#then
#  echo "# This option is for merging kernel-dependent packages and external modules that"
#  echo "# are configured against this kernel label."
#  echo "boot/kernel/pentoo/packages: pentoo/pentoo"
#elif [ "${target}" = "livecd-stage2-core" ]; then
#  echo "# This option is for merging kernel-dependent packages and external modules that"
#  echo "# are configured against this kernel label."
#  echo "boot/kernel/pentoo/packages: pentoo/pentoo-core"
#fi

echo "subarch: ${subarch}"

if [ ${label_arch} = amd64 ]
then
	echo "cflags: -O3 -mtune=core2 -pipe -frecord-gcc-switches"
	echo "cxxflags: -O3 -mtune=core2 -pipe -frecord-gcc-switches"
	echo "fflags: -O3 -mtune=core2 -pipe -frecord-gcc-switches"
	echo "fcflags: -O3 -mtune=core2 -pipe -frecord-gcc-switches"
	echo "common_flags: -O3 -mtune=core2 -pipe -frecord-gcc-switches"
elif [ ${label_arch} = x86 ]
then
	echo "cflags: -O3 -mtune=pentium-m -pipe -fomit-frame-pointer -frecord-gcc-switches"
	echo "cxxflags: -O3 -mtune=pentium-m -pipe -fomit-frame-pointer -frecord-gcc-switches"
	echo "fflags: -O3 -mtune=pentium-m -pipe -fomit-frame-pointer -frecord-gcc-switches"
	echo "fcflags: -O3 -mtune=pentium-m -pipe -fomit-frame-pointer -frecord-gcc-switches"
	echo "common_flags: -O3 -mtune=pentium-m -pipe -fomit-frame-pointer -frecord-gcc-switches"
fi

if [ "${target}" = stage4-pentoo ] || [ "${target}" = "stage4-pentoo-core" ] || [ "${target}" = "stage4-pentoo-full" ] || [ "${target}" = "stage4-docker" ] || [ "${target}" = "stage4-seed" ]
then
	echo "target: stage4"
elif [[ ${target} = binpkg-update* ]]
then
	echo "target: stage4"
elif [ "${target}" = "livecd-stage2-core" ]
then
  echo "target: livecd-stage2"
elif [ "${target}" = "livecd-stage2-full" ]
then
  echo "target: livecd-stage2"
else
	echo "target: ${target}"
fi

#fix profiles
case ${target} in
	stage1|stage2|stage3)
		echo "profile: pentoo:pentoo/hardened/linux/${label_arch}/23.0/split-usr/bootstrap"
		;;
	stage4|stage4-seed|stage4-pentoo|stage4-pentoo-full|stage4-pentoo-core|stage4-docker|binpkg-update-seed|binpkg-update)
		echo "profile: pentoo:pentoo/hardened/linux/${label_arch}/23.0/split-usr"
		;;
	livecd-stage2-core|livecd-stage2|livecd-stage2-full)
		echo "profile: pentoo:pentoo/hardened/linux/${label_arch}/23.0/split-usr"
		;;
esac

[ "${target}" = "stage1" ] && cat /usr/src/pentoo/pentoo-livecd/livecd/specs/stage1-common.spec

if [ "${target}" = "livecd-stage2" ] || [ "${target}" = "livecd-stage2-full" ] || [ "${target}" = "livecd-stage2-core" ]
then
  cat /usr/src/pentoo/pentoo-livecd/livecd/specs/livecd-stage2-common.spec
fi

#kitchen sink
case ${target} in
	stage4)
		echo "stage4/fsscript: /usr/src/pentoo/pentoo-livecd/livecd/specs/fsscripts/fsscript-stage4.sh"
		echo "stage4/packages: --update --deep --newuse @world"
    #echo "stage4/rm: /usr/lib/debug /catalyst"
    echo "stage4/rm: /catalyst /tmp/* /etc/portage/gnupg"
		;;
	stage4-seed)
		#stage1 builds with this as it is (no update_seed), so it has to update everything stage1 uses
		echo "stage4/packages: --update --deep --newuse --changed-deps --with-bdeps=y --oneshot @world sys-devel/gcc dev-libs/mpfr dev-libs/mpc dev-libs/gmp sys-libs/glibc app-arch/lbzip2 dev-build/libtool dev-lang/perl net-misc/openssh dev-libs/openssl sys-libs/readline sys-libs/ncurses app-portage/gemato x11-libs/libpciaccess"
		echo "stage4/rm: /catalyst /tmp/* /etc/portage/gnupg"
		;;
	stage4-pentoo)
		echo "stage4/fsscript: /usr/src/pentoo/pentoo-livecd/livecd/specs/fsscripts/fsscript-stage4-pentoo.sh"
		echo "stage4/use: livecd livecd-stage1 -office -pentoo-full -libzfs -video_cards_fglrx -video_cards_nvidia -video_cards_virtualbox"
		echo "stage4/packages: --update --deep --newuse pentoo/pentoo"
    #echo "stage4/rm: /usr/lib/debug /catalyst"
    echo "stage4/rm: /catalyst /tmp/* /etc/portage/gnupg"
		;;
	stage4-pentoo-full)
		echo "stage4/fsscript: /usr/src/pentoo/pentoo-livecd/livecd/specs/fsscripts/fsscript-stage4-pentoo.sh"
		echo "stage4/use: livecd livecd-stage1 -libzfs -video_cards_fglrx -video_cards_nvidia -video_cards_virtualbox"
		echo "stage4/packages: --update --deep --newuse pentoo/pentoo"
    #echo "stage4/rm: /usr/lib/debug /catalyst"
    echo "stage4/rm: /catalyst /tmp/* /etc/portage/gnupg"
		;;
	stage4-pentoo-core)
		echo "stage4/fsscript: /usr/src/pentoo/pentoo-livecd/livecd/specs/fsscripts/fsscript-stage4-pentoo.sh"
		echo "stage4/use: livecd pentoo-minimal livecd-stage1 -libzfs -video_cards_fglrx -video_cards_nvidia -video_cards_virtualbox"
		echo "stage4/packages: --update --deep --newuse pentoo/pentoo-core"
    #echo "stage4/rm: /usr/lib/debug /catalyst"
    echo "stage4/rm: /catalyst /tmp/* /etc/portage/gnupg"
		;;
	stage4-docker)
		echo "stage4/fsscript: /usr/src/pentoo/pentoo-livecd/livecd/specs/fsscripts/docker-prep.sh"
		echo "stage4/use: -livecd pentoo-minimal pentoo-in-a-container"
		echo "stage4/packages: --update --deep --newuse pentoo/pentoo-core"
    echo "stage4/rm: /usr/lib/debug /catalyst /var/db/repos/* /var/cache/edb/dep/* /var/log/emerge.log /var/log/emerge-fetch.log /etc/portage/profile /usr/share/doc /tmp/* /etc/portage/gnupg"
		;;
	binpkg-update*)
		echo "stage4/use: livecd livecd-stage1 pentoo-full -libzfs -video_cards_fglrx -video_cards_nvidia -video_cards_virtualbox"
		echo "stage4/packages: --update --deep --newuse pentoo/pentoo"
		echo "stage4/fsscript: /usr/src/pentoo/pentoo-livecd/livecd/specs/fsscripts/call-pentoo-updater.sh"
    #echo "stage4/rm: /usr/lib/debug /catalyst"
    echo "stage4/rm: /catalyst /tmp/* /etc/portage/gnupg"
		;;
esac
