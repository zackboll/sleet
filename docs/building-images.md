# Building Container Images

If you do not have access to the remote registry (`registry.gitlab.com`) or prefer to compile and build the project from source, you can build the container images locally before starting the environment.

Run the following Make target from the root of the project to build the required images and start the environment:

```bash
make compose-build-up
```

For source-mounted development (using the builder image), you can use the dev target instead:

```bash
make compose-dev-up
```

## Runtime package maintenance

The runtime image is based on [AlmaLinux 10 Micro](https://wiki.almalinux.org/containers/docker-images#almalinux-micro), which intentionally ships without a package manager. When an official Micro image still contains a package with a fixed security advisory, the `runtime-update` stage in the `Containerfile` applies the fix using the vendor's [DNF installroot approach](https://github.com/AlmaLinux/container-images/blob/e25bfab51052067a3b1e4b591fa00418cda8897a/Containerfiles/10/Containerfile.micro):

1. `runtime-base` resolves the pinned Micro image (`RUNTIME_IMAGE`) for the native build architecture.
2. `runtime-update` copies that filesystem into the pinned full AlmaLinux image of the same minor release, which provides DNF, RPM, and the AlmaLinux 10 signing key.
3. `scripts/update-runtime-rpms.sh` upgrades only the reviewed packages from the official HTTPS BaseOS repository. Transport verification (`sslverify`), signed repository metadata (`repo_gpgcheck`), and RPM signatures (`gpgcheck`) are all required. The script also checks the signing key file digest (fingerprint `EE6DB7B98F5BF5EDD9DA0DE5DEE5C11CC2A1E572`).
4. The script prints the RPM inventory before and after the transaction, checks the RPM database, and fails unless the result exactly matches the original inventory with only the reviewed packages changed to the reviewed version and native architecture.
5. The `runtime` stage starts from `scratch` and copies only the updated Micro filesystem. DNF, RPM executables, the DNF cache, and the update image are not included. The RPM database and DNF transaction history remain available to SBOM and vulnerability scanners.

The current maintenance updates `glibc`, `glibc-common`, and `glibc-minimal-langpack` from `2.39-147.el10_3.alma.1` (the `10.3-20261116` Micro image) to `2.39-147.el10_3.3.alma.1`. This is the newest signed build in the 10.3 BaseOS repository. It includes the [ALSA-2026:110775](https://errata.almalinux.org/10/ALSA-2026-110775.html) fixes (CVE-2026-84243 and CVE-2026-136270, first shipped in `2.39-147.el10_3.2.alma.1`), and its package changelog also records a later CVE-2026-146838 fix. The update image is pinned in the `runtime-update` stage rather than in a top-level `ARG`, so the builder dependency cache keys are not affected.

### Reproducibility

The image index digests are pinned, and the update image matches the runtime minor release. The update is constrained to exact package versions. Repository metadata and package availability are live. Builds are not offline or bit-for-bit reproducible, but the result is checked: if a pinned version becomes unavailable or the transaction would change anything else, the build fails instead of silently drifting.

The GitLab CI component (`hwsk-service@v2.0.1`) does not override `RUNTIME_IMAGE`, so the `Containerfile` default applies. The builder image (`BUILD_IMAGE`) is unchanged. Build runtime images on the target architecture so RPM scriptlets run natively.

### Refreshing or removing the maintenance

When a new official Micro image is published, compare its RPM inventory and run the container scan for both `amd64` and `arm64` before changing the pins. If the official image already contains the reviewed versions, remove the `runtime-update` stage and the script and use the Micro image directly. Otherwise, update `RUNTIME_IMAGE`, the matching update image, and the reviewed package version together.
