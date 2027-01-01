[`rack.json`](https://github.com/TimeZHero/laravel-production-ready/blob/main/rack.json) is for AWS, on rack and CLI 3.26.3 or newer. Other clouds support only part of it.

## Setup

- **New rack:** apply the whole file when you [install it](Deploying-on-Convox.md#once-per-rack).
- **Rack in use:** apply it in steps, in this order, with `convox rack params set <name>=<value> -r <rack>`.

| Step | Parameter | Effect on a live rack |
| --- | --- | --- |
| 1 | `proxy_protocol`, alone | **5–10 minutes of downtime** |
| 2 | `router_type: envoy-gateway` | None: traffic moves when the new router is ready. See [below](#moving-to-envoy) |
| 3 | `pod_identity_agent_enable`, alone | None. Let it finish before the next step |
| 4 | `imds_http_hop_limit`, `fast_image_pull_enable`, `ebs_volume_encryption_enabled` | Replace every server |
| 5 | The rest | See the next table |

`high_availability` can only be set when the rack is created.

## Can Break Existing Apps

| Parameter | What stops working | Fix |
| --- | --- | --- |
| `network_policy_enable` | Calls between apps on internal addresses | Use the public domain |
| `imds_*`, `*_imds_block_enabled` | Apps and builds using the server's AWS permissions | [Pod Identity](AWS-Pod-Identity.md) or keys |
| `app_rack_url_disable` | Apps that call the Rack API | Set their own token from `convox rack access` as `RACK_URL` first |
| `build_registry_scope: app` | Base images shared between apps in the rack's registry | Move them to another registry |
| `deploy_progress_deadline`, `deploy_crash_restart_limit` | Apps that start slowly, or exit while they wait | [Their own limits](Deploy-Failure-Detection.md#change-the-limits) |

## Moving to Envoy

Not tried on one of our racks yet. nginx's router was [retired](https://kubernetes.io/blog/2025/11/11/ingress-nginx-retirement/) by Kubernetes. Apps, domains and certificates stay as they are.

1. Set `router_type=envoy-gateway`. `convox rack` shows the progress and what blocks it.
2. Once it works, remove nginx:

   ```bash
   convox rack params set router_migration=complete -r <rack>
   ```

To go back before step 2, set `router_type=nginx`. Not available on DigitalOcean.

## Good to Know

- **`eks_access_entries` can't be turned off again.**
- **`pod_security_standard: restricted` only warns.** Add `pod_security_mode=enforce` only if every app is hardened like `convox.yml` and uses managed databases: containerized ones are rejected.
- **`router_log_redact_params` hides secrets in query strings only.** Add your own names. It can't hide tokens in the path (`/reset-password/{token}`), names with brackets (`user[token]`), or anything in the container's own nginx log.
- **`disable_convox_resolver` is no longer needed** with `proxy_protocol`: remove it.
- **With FrankenPHP, a slow upload keeps a worker busy:** Envoy passes it on as it arrives. The other engines have nginx in the container to collect it first.

---

← [Deploying on Convox](Deploying-on-Convox.md) | [Home](Home.md) | [Environment Scope](Environment-Scope.md) →
