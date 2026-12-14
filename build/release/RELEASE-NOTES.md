Security maintenance release of the pairox ingress-nginx fork.

- Based on upstream ingress-nginx controller v1.15.1 / chart 4.15.1.
- Backports CVE-2026-132779 from NGINX 1.30.8 and CVE-2026-137663, CVE-2026-141128, CVE-2026-141132, CVE-2026-141133, CVE-2026-141135 and CVE-2026-141138 from 1.30.9.
- Retains the NGINX security patch stack from chainguard-forks/ingress-nginx commit 29e7c87140a9d88ffd3cf26ff07852bb81dc0a4a, including CVE-2026-123633 and CVE-2026-123007.
- Rebuilds NGINX 1.27.1 and every bundled module together; the HTTP/2 fix changes an internal struct. External dynamic modules must be rebuilt against the patched headers.
- Publishes amd64/arm64 controller, chroot controller, NGINX base and admission helper images through GitHub Actions.
- Pins the packaged Helm chart to the published multiarch image digests.
- Keeps the chart name, release resource names, selectors, IngressClass and values structure.

Helm repository: https://raw.githubusercontent.com/pairox/ingress-nginx/gh-pages

OCI repository: oci://ghcr.io/pairox/ingress-nginx/charts

Changing from upstream 4.12.1 also includes the intervening upstream changes through 4.15.1. Validate your Kubernetes version, annotations and custom values in staging. Do not use `--reuse-values` for this migration: provide the maintained values file so upstream image overrides do not keep the vulnerable image running.

NGINX still reports 1.27.1 because these are source backports. Version-only scanners may report the original CVEs despite the patches. This release does not claim that all components are free of all vulnerabilities.
