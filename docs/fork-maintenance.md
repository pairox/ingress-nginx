# Поддержка форка

Форк основан на последнем upstream ingress-nginx v1.15.1. Сборка и публикация выполняются только в GitHub Actions, workflow **Build and release**.

## Установка и обновление

После успешного завершения workflow chart доступен как обычный Helm repository и как OCI package:

```hcl
resource "helm_release" "ingress-nginx" {
  name             = "ingress-nginx"
  repository       = "https://raw.githubusercontent.com/pairox/ingress-nginx/gh-pages"
  chart            = "ingress-nginx"
  version          = "4.15.3"
  namespace        = "ingress-nginx"
  create_namespace = true
  values           = [file("./modules/ingress-nginx/nginx_ingress_values.yaml")]
}
```

OCI-адрес для поддерживающего OCI Helm provider: `oci://ghcr.io/pairox/ingress-nginx/charts`, имя chart — `ingress-nginx`.

Сохраняются имя chart, имена ресурсов, selectors и IngressClass `k8s.io/ingress-nginx`. Это позволяет выполнить обычный Helm upgrade без удаления релиза. Переход с 4.12.1 также включает изменения upstream до 4.15.1: совместимость конкретных values и аннотаций нужно проверить на проекте. Контроллер v1.15.1 тестировался upstream на Kubernetes 1.31–1.35.

В пользовательском values-файле проверьте `controller.image.*` и `controller.admissionWebhooks.patch.image.*`: явные старые registry/tag/digest перекрывают безопасные значения нового chart. Не переносите автоматически весь старый `helm get values --all`; не используйте `--reuse-values` для миграции. Terraform должен передавать только ваши пользовательские настройки.

Перед первым использованием проверьте анонимное скачивание пакетов GHCR: кластеры должны скачивать их без `imagePullSecrets`. Если пакет оказался приватным, измените его visibility на Public в настройках GitHub Packages. Публикуются `ingress-nginx/nginx`, `ingress-nginx/controller`, `ingress-nginx/controller-chroot`, `ingress-nginx/kube-webhook-certgen`, `ingress-nginx/charts/ingress-nginx` в namespace `pairox`. GitHub Pages не требуется: HTTP Helm repository работает через raw.githubusercontent.com и GitHub Releases.

## Обновление 4.15.3

Патчи 59–65 перенесены из [NGINX 1.30.8 и 1.30.9](https://github.com/nginx/nginx/compare/release-1.30.7...release-1.30.9). В заголовках патчей указаны исходные коммиты. Перенос охватывает обработку TLS, тела запроса, заголовков, имён файлов, QUIC и MP4. В 1.27.1 отсутствует ngx_event_openssl_cache.c, поэтому патч 63 содержит только изменения для существующих файлов. Модуль MP4 в рабочем образе остаётся выключенным.

## Исправления HTTP/2

Использован проверяемый исходный набор патчей:

- Источник: https://github.com/chainguard-forks/ingress-nginx/commit/29e7c87140a9d88ffd3cf26ff07852bb81dc0a4a
- `51_nginx-1.27.1-CVE-2026-123633.patch`: сброс reusable-статуса соединения при создании stream; оригинальный коммит NGINX `0c87dd1db413e440a4e3ef7ee8acc518509e8809`.
- `52_nginx-1.27.1-CVE-2026-123007.patch`: учёт queued DATA при проверке WINDOW_UPDATE; оригинальный коммит NGINX `b89c4100bf6762a45e4a6463eaf4b70368277c94`.
- Перенесены также предшествующие security-патчи 35–50 и сопутствующие патчи 53–58 из того же коммита.
- NGINX остаётся версии 1.27.1 с backport-патчами. Строка версии сама по себе не подтверждает наличие или отсутствие исправления.
- Патчи меняют внутренние структуры: все включённые модули собираются заново в одном build. Внешние `.so` необходимо пересобрать с теми же заголовками.

Сведения производителя: https://nginx.org/en/security_advisories.html

## Порядок выпуска

1. Изменить патчи/зависимости, обновить `TAG`, `images/nginx/TAG`, `NGINX_BASE`, `Chart.yaml`, image tags в `values.yaml` и release notes. Версии опубликованных релизов не переиспользовать.
2. Push в `main` запускает сборку на нативных amd64 и arm64 runners.
3. CI проверяет Helm templates, upstream unit tests, Go tests и HTTP/2 на NGINX с AddressSanitizer.
4. На amd64 создаётся отдельный kind-кластер: установка upstream 4.12.1, HTTP/1.1 и HTTP/2 запросы, upgrade на новый образ, проверка Service UID и rollback. Кластер удаляется при любом результате.
5. Только после успешных проверок публикуются version tags, multiarch manifests, chart с digest pinning, GitHub Release и `gh-pages/index.yaml`.
6. Обновления рабочих проектов выполняются отдельно после проверки их values. Эти проверки не гарантируют отсутствие всех CVE или совместимость с любыми конфигурациями.

Обычный новый push не должен перезаписывать уже выпущенную версию. Для повторной публикации незавершённого выпуска используйте тот же исходный коммит; для новых исходников увеличивайте версии.
