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

## AlmaLinux Micro runtime maintenance

The runtime uses [AlmaLinux 10 Micro](https://wiki.almalinux.org/containers/docker-images#almalinux-micro), which intentionally ships without a package manager. The Containerfile pins the multi-architecture indexes for both the `10.3-20261116` Micro image and the matching full AlmaLinux image used only for the update stage. The GitLab CI component passes `RUNTIME_IMAGE` explicitly; keep its `runtime_image_base` input in sync with the Containerfile default.

The update stage follows the vendor's [DNF installroot approach](https://github.com/AlmaLinux/container-images/blob/e25bfab51052067a3b1e4b591fa00418cda8897a/Containerfiles/10/Containerfile.micro). It updates `glibc`, `glibc-common`, and `glibc-minimal-langpack` together to `0:2.39-147.el10_3.2.alma.1` ([ALSA-2026:110775](https://errata.almalinux.org/10/ALSA-2026-110775.html)) through the official HTTPS 10.3 BaseOS repository, with both repository metadata and RPM signature checks enabled. The AlmaLinux 10 signing key comes from the pinned tools image. The script checks the RPM database before and after, logs both inventories, and rejects changes to unrelated packages. It cleans the DNF cache but preserves RPM records, transaction history, and package licenses. Only the updated Micro filesystem is copied into the final image, not DNF, RPM executables, or the tool image itself.

The base image digests and expected RPM versions are pinned; BaseOS metadata and package availability are live, so the build is not an offline or bit-for-bit reproducible build. If the requested RPMs become unavailable or the transaction cannot produce exactly the expected result, the build fails. Review any replacement versions or newer Micro images on both architectures under the unchanged HIGH/CRITICAL scan policy before changing the pins. If an official patched Micro image is available, prefer removing the temporary update stage when refreshing the runtime base.

The update uses ordinary multi-stage Containerfile instructions and does not require a package manager or mount command on the build host. Build on the target architecture so RPM scriptlets run natively. The Rust builder and `builder-cache` interface are unchanged; normal Sleet runtime tests and certification still apply.
