## ingress-nginx 4.15.4

- Build the controller, chroot controller and admission certificate helper with Go 1.26.12. All three images use `v1.15.1-pairox.3` on amd64 and arm64.
- Publish the NGINX base as `v2.2.10-pairox.3` with the same NGINX 1.27.1 source and security patches as chart 4.15.3.
- Use the release Go toolchain for unit tests. Test TLS 1.3 connection reuse and request body handling under AddressSanitizer.
- Check upgrades and rollbacks from upstream 4.12.1 and the previous stable fork release in separate kind clusters.
- Scan the published controller image with Trivy after release and weekly.

The packaged chart pins multiarch image digests. Chart templates and the values structure are unchanged. When upgrading from 4.15.3, check for custom image tags and digests that could override the new defaults.

Helm repository: https://raw.githubusercontent.com/pairox/ingress-nginx/gh-pages

OCI repository: oci://ghcr.io/pairox/ingress-nginx/charts

Changing from upstream 4.12.1 also includes the intervening upstream changes through 4.15.1. Validate your Kubernetes version, annotations and custom values in staging. Do not use `--reuse-values` for this migration: provide the maintained values file so upstream image overrides do not keep the vulnerable image running.

NGINX still reports 1.27.1 because these are source backports. Version-only scanners may report the original CVEs despite the patches. This release does not claim that all components are free of all vulnerabilities.
