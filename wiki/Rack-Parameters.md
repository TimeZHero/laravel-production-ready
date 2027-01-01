The rack-wide settings in `rack.json`, and which ones disrupt an existing rack.

[`rack.json`](https://github.com/TimeZHero/laravel-production-ready/blob/main/rack.json) is a sample set of rack parameters for AWS: only values that differ from Convox's defaults. Azure, GCP and DigitalOcean racks support few of them (no `proxy_protocol`, network policies or pod security standards, for example), so review the file against your provider's parameters. On an existing AWS rack, some of them recreate resources:

- `high_availability` is install-time only.
- `proxy_protocol` recreates the load balancer: 5–10 minutes of downtime. It needs `disable_convox_resolver`, otherwise pods calling an app's public domain reach the router without the PROXY header and are rejected.
- `fast_image_pull_enable` and `ebs_volume_encryption_enabled` replace every node.
- `eks_access_entries` cannot be turned off again. `aws-auth` keeps working, so existing `kubectl` access is unchanged.
- `network_policy_enable` blocks calls between apps on their internal addresses. Calls through public domains still work.
- `app_rack_url_disable` drops `RACK_URL`, which carries the rack API password, from every app at its next deploy. An app that calls the Rack API needs its own `convox rack access` token set as `RACK_URL` first. Needs rack and CLI 3.26.1+: older racks remove the parameter with a notice.
- `build_imds_block_enabled` is meant to stop Dockerfile `RUN` steps from reading the node role through IMDS: a build that calls AWS (`aws s3 cp`, for example) needs credentials passed as build args.
- `deploy_progress_deadline` and `deploy_crash_restart_limit` turn on [Deploy Failure Detection](Deploy-Failure-Detection.md) for every app on the rack. An app whose containers exit while they wait (an entrypoint that exits on a busy migration lock, a boot that seeds for minutes) gets rolled back: give it its own `deployment` values in its `convox.yml`, or `crashRestartLimit: -1` to opt out. Needs rack 3.25.5+.
- `pod_security_standard: restricted` only warns (`pod_security_mode` defaults to `warn`). Set `enforce` only when every app on the rack hardens all its services like [`convox.yml`](https://github.com/TimeZHero/laravel-production-ready/blob/main/convox.yml) and uses managed resources (`rds-*`, `elasticache-*`): containerized `mariadb`, `redis` and the like are rejected.

`router_log_redact_params` masks the listed query parameters (tokens, passwords, OAuth codes) in the router logs. Add your app's own secret names. It does not reach tokens in the path, such as Laravel's `/reset-password/{token}`, names with brackets (`user[token]`), or the access log nginx writes inside the app container.

---

← [Deploying on Convox](Deploying-on-Convox.md) | [Home](Home.md) · Deploying on Convox | [Environment Scope](Environment-Scope.md) →
