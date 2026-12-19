#!/bin/sh

set -e

#IO load is CRUSHING my build system, so if a heavy IO operation is running, hold off on starting the next one
#rsync is used to copy from livecd-stage1 to livecd-stage2
while ps aux | grep "[r]sync -a --delete /catalyst/"
do
	echo IO at max, sleeping 2m
	sleep 2m
done
#this is unpacking a stage
while ps aux | grep "[t]ar -I pixz -xpf /catalyst/"
do
	echo IO at max, sleeping 2m
	sleep 2m
done
#this is packing a stage
while ps aux | grep "[t]ar -I pixz -cpf /catalyst/"
do
	echo IO at max, sleeping 2m
	sleep 2m
done
#removing tempfiles when complete
while ps aux | grep "[r]m -rf /catalyst/tmp/"
do
	echo IO at max, sleeping 2m
	sleep 2m
done
#bug 461824 script (grep of majority of stage)
while ps aux | grep "[g]rep -r _portage_reinstall_"
do
	echo IO at max, sleeping 2m
	sleep 2m
done
#end excessive IO handling

rm -rf /usr/src/pentoo/pentoo-livecd/livecd/isoroot/modules/*

#unfuck repos.conf
#mkdir -p /dev/shm/portage/rootfs/etc/portage/repos.conf/
#cp /usr/src/pentoo/pentoo-livecd/livecd/automation/docker/pentoo-core/files/[pg]entoo.conf /dev/shm/portage/rootfs/etc/portage/repos.conf/
##make the gentoo portage module
rm -rf /dev/shm/portage/rootfs/var/db/repos/gentoo
mkdir -p /dev/shm/portage/rootfs/var/db/repos/gentoo
mkdir -p /catalyst/tmp/repos/gentoo
mount /var/tmp/catalyst/snapshots/gentoo-latest.sqfs /catalyst/tmp/repos/gentoo
rsync -aEXu --delete /catalyst/tmp/repos/gentoo/* /dev/shm/portage/rootfs/var/db/repos/gentoo
umount /catalyst/tmp/repos/gentoo
##add the distfiles we want
mkdir -p /dev/shm/distfiles/rootfs/var/cache/distfiles/
#make sure it's all in the local store too
#ACCEPT_LICENSE="Broadcom" emerge -FO b43-firmware b43legacy-firmware
ACCEPT_KEYWORDS="-* amd64" USE="tools" emerge -fO '=x11-drivers/nvidia-drivers-580*'
#ACCEPT_KEYWORDS="-* x86" linux32 emerge -FO nvidia-drivers

##if we don't clean this out it gets big.  this box doesn't reboot much
rm -rf /dev/shm/distfiles/*
#ACCEPT_LICENSE="Broadcom" DISTDIR="/dev/shm/distfiles/" emerge -FO b43-firmware b43legacy-firmware
DISTDIR="/dev/shm/distfiles/" ACCEPT_KEYWORDS="-* amd64" USE="tools" emerge -fO '=x11-drivers/nvidia-drivers-580*'
#DISTDIR="/dev/shm/distfiles/" ACCEPT_KEYWORDS="-* x86" linux32 emerge -FO nvidia-drivers
#remove the older version of 64 bit driver
#rm -f /dev/shm/distfiles/NVIDIA-Linux-x86_64-390.??.run
rm -rf /dev/shm/distfiles/tmp
mkdir -p /dev/shm/distfiles/tmp
#cp /dev/shm/distfiles/{*[Ll]inux*,xvba*} /dev/shm/distfiles/tmp/
cp /dev/shm/distfiles/*[Ll]inux-x86* /dev/shm/distfiles/tmp/
cp /dev/shm/distfiles/nvidia-*.tar.*z* /dev/shm/distfiles/tmp/
cp /dev/shm/distfiles/NVIDIA-kernel-module-source-* /dev/shm/distfiles/tmp/
#rm /dev/shm/distfiles/tmp/nvidia-installer*
#cp /dev/shm/distfiles/broadcom-wl* /dev/shm/distfiles/tmp/
#cp /dev/shm/distfiles/wl_apsta-3.130.20.0.o /dev/shm/distfiles/tmp
mkdir -p /dev/shm/portage/rootfs/var/cache/distfiles
rsync -aEXu --progress --delete /dev/shm/distfiles/tmp/  /dev/shm/portage/rootfs/var/cache/distfiles/
#double check that we have what we expect in here so I don't mess up again
DISTDIR=/dev/shm/portage/rootfs/var/cache/distfiles/ ACCEPT_KEYWORDS="-* amd64" USE="tools" emerge -fO '=x11-drivers/nvidia-drivers-580*'
## add the pentoo overlay
mkdir -p /dev/shm/portage/rootfs/var/db/repos/pentoo/
cd /var/db/repos/pentoo
sudo -u portage git pull
cd /tmp
rsync -aEXu --progress --delete /var/db/repos/pentoo/ /dev/shm/portage/rootfs/var/db/repos/pentoo/
chown root:root /dev/shm/portage/rootfs/var/db/repos
chown root:root /dev/shm/portage/rootfs/var/db
chown root:root /dev/shm/portage/rootfs/var/cache
chown root:root /dev/shm/portage/rootfs/var
chown root:root /dev/shm/portage/rootfs
chown root:root /dev/shm/portage
chown portage:portage -R /dev/shm/portage/rootfs/var/cache/distfiles
chown portage:portage -R /dev/shm/portage/rootfs/var/db/repos/pentoo
chown portage:portage -R /dev/shm/portage/rootfs/var/db/repos/gentoo
# make the unified squashfs module
mksquashfs /dev/shm/portage/rootfs/ "/usr/src/pentoo/pentoo-livecd/livecd/isoroot/modules/portage_and_overlay-$(date "+%Y%m%d").lzm" -comp zstd -Xcompression-level 22 -b 1048576 -no-recovery -noappend
sqfs2tar "/usr/src/pentoo/pentoo-livecd/livecd/isoroot/modules/portage_and_overlay-$(date "+%Y%m%d").lzm" -c xz > /usr/src/pentoo/pentoo-livecd/livecd/automation/docker/pentoo/portage_and_overlay.tar.xz
cp /usr/src/pentoo/pentoo-livecd/livecd/automation/docker/pentoo/portage_and_overlay.tar.xz /usr/src/pentoo/pentoo-livecd/livecd/automation/docker/pentoo-core/portage_and_overlay.tar.xz
cp /usr/src/pentoo/pentoo-livecd/livecd/automation/docker/pentoo/portage_and_overlay.tar.xz /usr/src/pentoo/pentoo-livecd/livecd/automation/docker/pentoo-core-ci/portage_and_overlay.tar.xz
cp /usr/src/pentoo/pentoo-livecd/livecd/automation/docker/pentoo/portage_and_overlay.tar.xz /usr/src/pentoo/pentoo-livecd/livecd/automation/docker/pentoo-gui/portage_and_overlay.tar.xz
cp /usr/src/pentoo/pentoo-livecd/livecd/automation/docker/pentoo/portage_and_overlay.tar.xz /usr/src/pentoo/pentoo-livecd/livecd/automation/docker/pentoo-full/portage_and_overlay.tar.xz
cp /usr/src/pentoo/pentoo-livecd/livecd/automation/docker/pentoo/portage_and_overlay.tar.xz /usr/src/pentoo/pentoo-livecd/livecd/automation/docker/pentoo-full-gui/portage_and_overlay.tar.xz
cp /usr/src/pentoo/pentoo-livecd/livecd/automation/docker/pentoo/portage_and_overlay.tar.xz /usr/src/rfhs/rfctf-container/contestant_containers/portage_and_overlay.tar.xz
cp /usr/src/pentoo/pentoo-livecd/livecd/automation/docker/pentoo/portage_and_overlay.tar.xz /usr/src/rfhs/rfctf-container/infrastructure_containers/portage_and_overlay.tar.xz

#drop the files into the mirror for the next sync
rsync -aEuh --progress --delete --omit-dir-times /usr/src/pentoo/pentoo-livecd/livecd/isoroot/modules/ /mnt/mirror/local_mirror/modules/
