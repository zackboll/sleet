#!/bin/sh
# Run only in the AlmaLinux update stage; no tooling is copied into the runtime.
set -eu

root=/mnt/sys-root
repo=sleet-almalinux-baseos
key=/etc/pki/rpm-gpg/RPM-GPG-KEY-AlmaLinux-10
fixed=2.39-147.el10_3.2.alma.1
packages='glibc glibc-common glibc-minimal-langpack'
query='%{NAME}\t%{EPOCHNUM}:%{VERSION}-%{RELEASE}\t%{ARCH}\n'
export LC_ALL=C

inventory() {
    rpm --root "$root" -qa --qf "$query" > /tmp/runtime-rpms.unsorted
    sort /tmp/runtime-rpms.unsorted
}

baseos() {
    dnf -y --installroot "$root" --releasever 10.3 \
        --repofrompath="$repo,https://repo.almalinux.org/almalinux/10.3/BaseOS/\$basearch/os/" \
        --disablerepo='*' --enablerepo="$repo" \
        --setopt="$repo.sslverify=1" --setopt="$repo.gpgcheck=1" \
        --setopt="$repo.repo_gpgcheck=1" --setopt="$repo.gpgkey=file://$key" \
        --setopt=install_weak_deps=False "$@"
}

rpmdb --root "$root" --verifydb
inventory > /tmp/runtime-rpms.before
printf 'Runtime RPM inventory before update:\n'
cat /tmp/runtime-rpms.before
baseos upgrade "glibc-$fixed" "glibc-common-$fixed" "glibc-minimal-langpack-$fixed"
rpmdb --root "$root" --verifydb
inventory > /tmp/runtime-rpms.after
printf 'Runtime RPM inventory after update:\n'
cat /tmp/runtime-rpms.after

for pkg in $packages; do
    test "$(rpm --root "$root" -q --qf '%{EPOCHNUM}:%{VERSION}-%{RELEASE}\n' "$pkg")" = "0:$fixed"
done
# Fail rather than silently adding packages or updating an unrelated package.
for state in before after; do
    awk -F '\t' '$1 !~ /^(glibc|glibc-common|glibc-minimal-langpack|gpg-pubkey)$/' \
        "/tmp/runtime-rpms.$state" > "/tmp/runtime-rpms.other.$state"
done
test "$(cat /tmp/runtime-rpms.other.before)" = "$(cat /tmp/runtime-rpms.other.after)"
baseos clean all
