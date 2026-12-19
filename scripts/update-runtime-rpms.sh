#!/bin/sh
# scripts/update-runtime-rpms.sh — Apply reviewed AlmaLinux security updates to
# the Micro runtime root filesystem.
#
# Runs only in the Containerfile runtime-update stage (full AlmaLinux image)
# against the Micro filesystem copied to /mnt/sys-root. No package-management
# tooling is copied into the runtime image. See docs/building-images.md.
#
# Exit 0 only when exactly the reviewed packages changed to the reviewed
# version for the native architecture; non-zero otherwise.

set -eu

root=/mnt/sys-root
release=10.3
repo=sleet-almalinux-baseos
key=/etc/pki/rpm-gpg/RPM-GPG-KEY-AlmaLinux-10
# AlmaLinux 10 signing key, fingerprint EE6DB7B98F5BF5EDD9DA0DE5DEE5C11CC2A1E572.
key_sha256=de57c3c0a2dcde88ff5b894e74335f55a0ec074815f36d472270d937c16f077b
# glibc 2.39-147.el10_3.3: includes the ALSA-2026:110775 fixes (CVE-2026-84243
# and CVE-2026-136270); its changelog also records a CVE-2026-146838 fix.
target=0:2.39-147.el10_3.3.alma.1
packages='glibc glibc-common glibc-minimal-langpack'
query='%{NAME}\t%{EPOCHNUM}:%{VERSION}-%{RELEASE}\t%{ARCH}\n'
export LC_ALL=C

inventory() {
    rpm --root "$root" -qa --qf "$query" > /tmp/runtime-rpms.unsorted
    sort /tmp/runtime-rpms.unsorted
}

baseos() {
    dnf -y --installroot "$root" --releasever "$release" \
        --repofrompath="$repo,https://repo.almalinux.org/almalinux/$release/BaseOS/\$basearch/os/" \
        --disablerepo='*' --enablerepo="$repo" \
        --setopt="$repo.sslverify=1" --setopt="$repo.gpgcheck=1" \
        --setopt="$repo.repo_gpgcheck=1" --setopt="$repo.gpgkey=file://$key" \
        --setopt=install_weak_deps=False --setopt=tsflags=nodocs "$@"
}

echo "$key_sha256  $key" | sha256sum -c -
arch=$(uname -m)
test "$(rpm --root "$root" -q --qf '%{ARCH}\n' glibc)" = "$arch"

rpmdb --root "$root" --verifydb
inventory > /tmp/runtime-rpms.before
printf 'Runtime RPM inventory before update:\n'
cat /tmp/runtime-rpms.before

version=${target#0:}
baseos upgrade "glibc-$version.$arch" "glibc-common-$version.$arch" \
    "glibc-minimal-langpack-$version.$arch"

rpmdb --root "$root" --verifydb
inventory > /tmp/runtime-rpms.after
printf 'Runtime RPM inventory after update:\n'
cat /tmp/runtime-rpms.after

# Build the expected inventory and require an exact match: no additions,
# removals, unrelated upgrades or mixed architectures.
awk -F '\t' -v OFS='\t' -v target="$target" -v pkgs="$packages" '
    BEGIN { n = split(pkgs, p, " "); for (i = 1; i <= n; i++) want[p[i]] = 1 }
    $1 in want { $2 = target }
    { print }
' /tmp/runtime-rpms.before > /tmp/runtime-rpms.expected
test "$(cat /tmp/runtime-rpms.expected)" = "$(cat /tmp/runtime-rpms.after)"
for pkg in $packages; do
    test "$(rpm --root "$root" -q --qf '%{EPOCHNUM}:%{VERSION}-%{RELEASE}.%{ARCH}\n' "$pkg")" = "$target.$arch"
done
printf 'Verified %s updated to %s on %s\n' "$packages" "$target" "$arch"

baseos clean all
# As in the vendor Micro recipe, drop the DNF cache and logs. Keep the RPM
# database and /var/lib/dnf transaction history for SBOM and scanners.
rm -rf "$root"/var/cache/dnf "$root"/var/log/dnf*.log* "$root"/var/log/hawkey.log
test ! -e "$root"/var/cache/dnf
