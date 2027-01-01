Cut the cost of a shared dev or staging environment on Convox: the app sleeps until someone opens it, and the scheduler runs in office hours only.

**Not for production.** None of this is in `rack.json` or `convox.yml`: turn it on only on the rack and apps that need it. AWS racks, 3.26.3 or newer.

| Service | When it runs |
| --- | --- |
| `app` | Starts on the first request, stops after 15 minutes without requests |
| `queue` | Already this way in every environment: a worker only while SQS has jobs ([Queue on SQS](Queue-on-SQS.md)) |
| `scheduler` | Monday to Friday, 8:00–19:00 |
| `db`, `redis` in the rack | Always. Only the [rack schedule](#turn-the-whole-rack-off) stops them |

You pay for servers, not containers: a sleeping service saves money only when the rack can then drop a server.

## 1. Enable It on the Rack

```bash
convox rack params set keda_enable=true keda_http_enable=true -r <rack>
```

`keda_http_enable` installs the [KEDA HTTP add-on](https://github.com/kedacore/http-add-on), still in beta. A deploy that uses it on a rack without it is refused.

## 2. Add a Dev Manifest

Copy `convox.yml` to `convox.dev.yml` and change two services. Leave their other keys as they are:

```yaml
services:
  app:
    # A request waits this long for the app to start
    timeout: 180
    scale:
      count: 0-1
      autoscale:
        cooldownPeriod: 900
        http:
          concurrency: 20
      cpu: 250
      memory: 1024

  scheduler:
    scale:
      count: 0-1
      autoscale:
        custom:
          - type: cron
            metadata:
              timezone: Europe/Rome
              start: 0 8 * * 1-5
              end: 0 19 * * 1-5
              desiredReplicas: "1"
      cpu: 120
      memory: 256
```

To keep the app awake in office hours too, and asleep on demand only outside them, add the same `custom` block to `app`, next to `http`. Nobody waits for a start during the day, but it saves less.

## 3. Trust Private Proxies

The add-on is one more proxy in front of the app, and it adds the router's address to `X-Forwarded-For`. With `trustProxies(at: '*')` Laravel would take the router for the visitor. In `bootstrap/app.php`:

```php
$middleware->trustProxies(at: 'private_ranges');
```

It is safe in every environment: see [Trusted Proxies](Trusted-Proxies.md#trusting-private-ranges).

## 4. Deploy and Wake It

```bash
convox deploy -m convox.dev.yml -a <app> -r <rack>
```

Then open the app, or make it the last step of the pipeline:

```bash
curl --fail --max-time 180 https://<domain>/up
```

**Don't skip this.** A deploy does not start an app that is asleep, so until the first request:

- the migrations don't run, and `queue` and `scheduler` wait for them (`RUN_MIGRATIONS=wait`);
- a broken release looks fine. Convox doesn't roll it back later either: the `curl` is what fails.

## Good to Know

- **Any request wakes the app**: bots, uptime monitors, webhooks. Leave dev out of the monitors. An open WebSocket keeps it awake.
- **The first visitor waits** for the container, the migrations and, if the rack dropped it, a new server. After 179 seconds they get a 504.
- **Calls from other services** must use the public domain. The internal address does not wake the app.
- **Tasks due while the scheduler is off are skipped**, not caught up.

## Turn the Whole Rack Off

On a rack that hosts only dev environments, stop its servers at night and on weekends. This stops everything on it, databases included:

```bash
convox rack params set schedule_rack_scale_down="0 19 * * 1-5" schedule_rack_scale_up="0 6 * * 1-5" -r <rack>
```

- Times are **UTC**, with no daylight saving.
- While it is off nothing wakes up, whoever calls.
- Databases keep their volume; the containerized Redis restarts empty.
- It has no effect on a rack with Karpenter.

Use either this or the per-service settings above, or both: sleeping in the day, off at night.

---

← [Deploy Failure Detection](Deploy-Failure-Detection.md) | [Home](Home.md) · Deploying on Convox
