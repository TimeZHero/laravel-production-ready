The app sleeps until someone opens it, and the scheduler runs in office hours only. **Not for production.** AWS racks, 3.26.3 or newer.

## Setup

1. Enable it on the rack. The add-on is still in beta:

   ```bash
   convox rack params set keda_enable=true keda_http_enable=true -r <rack>
   ```

2. Copy `convox.yml` to `convox.dev.yml` and change these keys only:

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

3. Set up [Trusted Proxies](Trusted-Proxies.md) with `'private_ranges'`, not `'*'`.
4. Deploy:

   ```bash
   convox deploy -m convox.dev.yml -a <app> -r <rack>
   ```

5. Wake the app, as the last step of the pipeline:

   ```bash
   curl --fail --max-time 180 https://<domain>/up
   ```

   **Don't skip it.** A deploy does not start a sleeping app: until the first request migrations don't run, and a broken release looks fine.

To keep the app awake in office hours, add the scheduler's `custom` block to `app`, next to `http`.

## Turn the Whole Rack Off

Stops every server at night and on weekends, with the databases that run on the rack. Times are in **UTC**:

```bash
convox rack params set schedule_rack_scale_down="0 19 * * 1-5" schedule_rack_scale_up="0 6 * * 1-5" -r <rack>
```

It has no effect on a rack with Karpenter.

## Good to Know

- **You save only if the rack can drop a server:** you pay for servers, not containers.
- **Any request wakes the app:** leave it out of uptime monitors. An open WebSocket keeps it awake.
- **The first visitor waits** for the start and the migrations. After 3 minutes they get a 504.
- **Other services must call it on its public domain:** the internal address does not wake it.
- **Tasks due while the scheduler is off are skipped.**

---

← [Deploy Failure Detection](Deploy-Failure-Detection.md) | [Home](Home.md)
