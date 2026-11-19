#!/usr/bin/env python3
"""Check fork image defaults and upgrade-sensitive Kubernetes identities."""
import json
import subprocess
from pathlib import Path
import yaml

ROOT = Path(__file__).resolve().parents[2]
CHART = ROOT / 'charts/ingress-nginx'
metadata = yaml.safe_load((CHART / 'Chart.yaml').read_text())
assert 'v' + metadata['appVersion'] == (ROOT / 'TAG').read_text().strip()

def render(extra=()):
    result = subprocess.check_output([
        'helm', 'template', 'ingress-nginx', str(CHART),
        '--namespace', 'ingress-nginx', *extra,
    ], text=True)
    return [doc for doc in yaml.safe_load_all(result) if doc]

docs = render()
deployment = next(d for d in docs if d['kind'] == 'Deployment')
assert deployment['metadata']['name'] == 'ingress-nginx-controller'
assert deployment['spec']['selector']['matchLabels'] == {
    'app.kubernetes.io/name': 'ingress-nginx',
    'app.kubernetes.io/instance': 'ingress-nginx',
    'app.kubernetes.io/component': 'controller',
}
image = deployment['spec']['template']['spec']['containers'][0]['image']
assert image.startswith('ghcr.io/pairox/ingress-nginx/controller:')
assert metadata['appVersion'] in image
assert 'k8s.io/ingress-nginx' == next(d for d in docs if d['kind'] == 'IngressClass')['spec']['controller']
for d in docs:
    if d['kind'] == 'Job':
        assert d['spec']['template']['spec']['containers'][0]['image'].startswith('ghcr.io/pairox/ingress-nginx/kube-webhook-certgen:')
# Deployment, DaemonSet and chroot retain the same public options.
daemon = next(d for d in render(('--set', 'controller.kind=DaemonSet')) if d['kind'] == 'DaemonSet')
assert daemon['metadata']['name'] == deployment['metadata']['name']
chroot = next(d for d in render(('--set', 'controller.image.chroot=true')) if d['kind'] == 'Deployment')
assert '/controller-chroot:' in chroot['spec']['template']['spec']['containers'][0]['image']
print('Fork image defaults, versions, selectors, IngressClass, DaemonSet and chroot: OK')
