The rack-wide settings in `rack.json`, and which ones disrupt an existing rack.

[`rack.json`](https://github.com/TimeZHero/laravel-production-ready/blob/main/rack.json) is a sample set of rack parameters for AWS: only values that differ from Convox's defaults. It needs rack and CLI 3.26.3 or newer. Azure, GCP and DigitalOcean racks support only some of them (no `proxy_protocol` or network policies, for example), so review the file against your provider's parameters. On an existing AWS rack, don't apply it in one go: some parameters recreate resources or need an order:

- `high_availability` is install-time only.
- `proxy_protocol` recreates the load balancer: 5–10 minutes of downtime. Change it in its own command, before `router_type`. If the rack has `disable_convox_resolver` only for this, remove it: since 3.26.2 pods can call public domains without it. The change reaches each app at its next deploy.
- `router_type: envoy-gateway` replaces ingress-nginx, which the Kubernetes project [retired](https://kubernetes.io/blog/2025/11/11/ingress-nginx-retirement/); Convox still patches its own build. Apps, domains and certificates stay as they are, with no redeploy.
  - Traffic moves on its own once every route is ready. `convox rack` shows the progress and what blocks it: `nginx_additional_config`, or nginx annotations Envoy does not support.
  - nginx stays as a standby, so both routers use node capacity. Once it works, remove nginx with `convox rack params set router_migration=complete`. `router_type=nginx` goes back.
  - Envoy sends uploads on as they arrive instead of collecting them first. The nginx in our images still collects them; FrankenPHP has none, so a slow upload can keep a worker busy.
  - Not available on DigitalOcean.
- `fast_image_pull_enable` and `ebs_volume_encryption_enabled` replace every node.
- `eks_access_entries` cannot be turned off again. `aws-auth` keeps working, so existing `kubectl` access is unchanged.
- `network_policy_enable` blocks calls between apps on their internal addresses. Calls through public domains still work.
- `app_rack_url_disable` drops `RACK_URL`, which carries the rack API password, from every app at its next deploy. An app that calls the Rack API needs its own `convox rack access` token set as `RACK_URL` first. Needs rack and CLI 3.26.1+: older racks remove the parameter with a notice.
- `imds_http_tokens`, `imds_http_hop_limit`, `pod_imds_block_enabled` and `build_imds_block_enabled` keep containers and Dockerfile `RUN` steps away from the AWS credentials of their node. The two blocks are network rules that start a few seconds after a container; the hop limit closes that gap.
  - An app or build that used the node's credentials loses AWS access: give apps [Pod Identity](AWS-Pod-Identity.md) or keys.
  - On an existing rack, set `pod_identity_agent_enable` first and let that update finish: the CLI refuses the hop limit without it. The hop limit replaces every node.
- `build_registry_scope: app` lets a build use only its own app's images from the rack registry. Public images (`redis`, `valkey/valkey`) and other registries work as before. A base image shared between apps must live outside the rack registry.
- `deploy_progress_deadline` and `deploy_crash_restart_limit` turn on [Deploy Failure Detection](Deploy-Failure-Detection.md) for every app on the rack. An app whose containers exit while they wait (an entrypoint that exits on a busy migration lock, a boot that seeds for minutes) gets rolled back: give it its own `deployment` values in its `convox.yml`, or `crashRestartLimit: -1` to opt out. Needs rack 3.25.5+.
- `pod_security_standard: restricted` only warns (`pod_security_mode` defaults to `warn`). Set `enforce` only when every app on the rack hardens all its services like [`convox.yml`](https://github.com/TimeZHero/laravel-production-ready/blob/main/convox.yml) and uses managed resources (`rds-*`, `elasticache-*`): containerized `mariadb`, `redis` and the like are rejected.

`router_log_redact_params` masks the listed query parameters (tokens, passwords, OAuth codes) in the router logs. Add your app's own secret names. It does not reach tokens in the path, such as Laravel's `/reset-password/{token}`, names with brackets (`user[token]`), or the access log nginx writes inside the app container.

---

← [Deploying on Convox](Deploying-on-Convox.md) | [Home](Home.md) · Deploying on Convox | [Environment Scope](Environment-Scope.md) →
