#!/usr/bin/env bash
set -euo pipefail
: "${REGISTRY:?Set REGISTRY}"
: "${GH_TOKEN:?Set GH_TOKEN}"
version=$(python3 -c 'import yaml; print(yaml.safe_load(open("charts/ingress-nginx/Chart.yaml"))["version"])')
tag="helm-chart-$version"
controller_version=$(cat TAG)
base_version=$(cat images/nginx/TAG)
# Released chart versions must never be overwritten, even after a later rebuild.
if gh release view "$tag" --repo "$GITHUB_REPOSITORY" >/dev/null 2>&1; then
  echo "Release $tag already exists; bump Chart.yaml, TAG and the base image tag before publishing."
  exit 1
fi
mkdir -p /tmp/release-digests
for image in nginx controller controller-chroot kube-webhook-certgen; do
  image_version=$controller_version
  if [ "$image" = nginx ]; then image_version=$base_version; fi
  docker buildx imagetools create --tag "$REGISTRY/$image:$image_version" \
    "$REGISTRY/$image:build-$GITHUB_SHA-amd64" \
    "$REGISTRY/$image:build-$GITHUB_SHA-arm64"
  docker buildx imagetools inspect "$REGISTRY/$image:$image_version" \
    --format '{{json .Manifest}}' > "/tmp/release-digests/$image.json"
done
# Pin the published chart to multiarch manifest digests. The checkout stays unchanged.
release_dir=$(mktemp -d)
cp -R charts/ingress-nginx "$release_dir/ingress-nginx"
export RELEASE_CHART="$release_dir/ingress-nginx"
python3 - <<'PY'
import json, os
from pathlib import Path
import yaml
p=Path(os.environ['RELEASE_CHART'])/'values.yaml'
s=p.read_text()
def digest(name):
    return json.loads(Path('/tmp/release-digests/'+name+'.json').read_text())['digest']
s=s.replace('    digest: ""', '    digest: '+digest('controller'), 1)
s=s.replace('    digestChroot: ""', '    digestChroot: '+digest('controller-chroot'), 1)
s=s.replace('        digest: ""', '        digest: '+digest('kube-webhook-certgen'), 1)
p.write_text(s)
PY
helm lint "$RELEASE_CHART" --strict
helm package "$RELEASE_CHART" --destination "$release_dir"
chart_package="$release_dir/ingress-nginx-$version.tgz"
echo "$GH_TOKEN" | helm registry login ghcr.io --username "$GITHUB_ACTOR" --password-stdin
helm push "$chart_package" "oci://ghcr.io/$GITHUB_REPOSITORY/charts"
# A draft is not advertised to Helm clients until all assets are uploaded.
gh release create "$tag" "$chart_package" --repo "$GITHUB_REPOSITORY" \
  --target "$GITHUB_SHA" --draft --title "ingress-nginx $version" \
  --notes-file build/release/RELEASE-NOTES.md
gh release edit "$tag" --repo "$GITHUB_REPOSITORY" --draft=false
site=$(mktemp -d)
rmdir "$site"
if git ls-remote --exit-code --heads origin gh-pages >/dev/null 2>&1; then
  git fetch origin gh-pages
  git worktree add --detach "$site" FETCH_HEAD
else
  git worktree add --detach "$site" HEAD
  git -C "$site" switch --orphan gh-pages
  git -C "$site" rm -rf --ignore-unmatch .
fi
cp "$chart_package" "$site/"
merge_args=()
if [ -f "$site/index.yaml" ]; then merge_args=(--merge "$site/index.yaml"); fi
helm repo index "$site" --url "https://github.com/$GITHUB_REPOSITORY/releases/download/$tag" "${merge_args[@]}"
# Packages live in GitHub Releases; only the index belongs on the website.
rm "$site/ingress-nginx-$version.tgz"
touch "$site/.nojekyll"
git -C "$site" config user.name "$GITHUB_ACTOR"
git -C "$site" config user.email "$GITHUB_ACTOR@users.noreply.github.com"
git -C "$site" add index.yaml .nojekyll
git -C "$site" commit -m "Publish Helm chart $version"
git -C "$site" push origin HEAD:refs/heads/gh-pages
git worktree remove "$site"
{
  echo "Helm chart: $version"
  echo "Repository: https://raw.githubusercontent.com/$GITHUB_REPOSITORY/gh-pages"
  echo "OCI: oci://ghcr.io/$GITHUB_REPOSITORY/charts"
  echo "Controller: $REGISTRY/controller:$controller_version"
} >> "$GITHUB_STEP_SUMMARY"
