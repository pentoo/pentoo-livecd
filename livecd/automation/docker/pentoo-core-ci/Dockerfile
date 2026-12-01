FROM scratch AS portage
ADD portage_and_overlay.tar.xz /

FROM pentoolinux/pentoo-core

# Metadata params
ARG BUILD_DATE
ARG VERSION

# https://github.com/opencontainers/image-spec/blob/master/annotations.md
LABEL org.opencontainers.image.created=$BUILD_DATE \
      org.opencontainers.image.vendor='Pentoo Linux' \
      org.opencontainers.image.version=$VERSION \
      org.opencontainers.image.title="Pentoo Linux" \
      org.opencontainers.image.description="Official Pentoo Linux docker image" \
      org.opencontainers.image.url='https://www.pentoo.org' \
      org.opencontainers.image.authors="Zero_Chaos"

# disable minimal (pentoo-core is default minimal)
#RUN sed -i 's# pentoo-minimal##' /etc/portage/make.conf

RUN --mount=type=bind,from=portage,source=/var/db/repos,target=/var/db/repos \
  #the image has no /etc/portage/gnupg and builds don't sync, so trust the binhost keys before emerging
  helper="$(portageq get_repo_path / pentoo)/pentoo/pentoo-core/files/pentoo-trust-helper" && \
  if [ -f "${helper}" ]; then bash "${helper}"; fi && \
  #only python -O and -OO use these
  export INSTALL_MASK="$(portageq envvar INSTALL_MASK) *.opt-1.pyc *.opt-2.pyc" && \
  FEATURES="-ipc-sandbox -network-sandbox -pid-sandbox" emerge -1 --getbinpkg=y --buildpkg=n --rebuilt-binaries=n --noreplace --jobs="$(nproc)" --load-average="$(nproc)" --quiet dev-lang/go && \
  #--deep=1 adds the build deps of what's in @world; without --update everything in @world is reinstalled
  FEATURES="-ipc-sandbox -network-sandbox -pid-sandbox" emerge --getbinpkg=y --buildpkg=n --rebuilt-binaries=n --update --deep=1 --with-bdeps=y --jobs="$(nproc)" --load-average="$(nproc)" --verbose --quiet @world && \
  eselect news read && \
  #nothing is installed in /var/empty, so with it as ROOT eclean-pkg --deep empties PKGDIR and every binrepos.conf location
  mkdir -p "$(portageq pkgdir)" && ROOT=/var/empty eclean-pkg --deep && \
  rm -rf /var/cache/{distfiles,edb/binhost,edb/dep}/* /etc/portage/gnupg /run/* /tmp/* /usr/lib/debug && \
  DISTDIR="$(portageq envvar DISTDIR)" && \
  if [ -d "${DISTDIR}" ]; then rm -rf "${DISTDIR:?}"/* ; fi
