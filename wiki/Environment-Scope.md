Give each Convox service only the variables its `convox.yml` declares.

By default every service receives every variable set with `convox env set`. Limit each service to what `convox.yml` declares (rack 3.26.2+):

```bash
convox apps params set EnvironmentScope=service -a <app>
```

- A service receives only the top-level `environment:` and its own, as `KEY` or `KEY=default`. Convox's own variables (`APP`, `RELEASE`, `SERVICE`, `PORT`, …) and resource variables (`DB_URL`, `REDIS_URL`, …) are unchanged.
- Dockerfile `ARG`s still read the whole app environment. That is why `COMPOSER_AUTH` is not declared in `convox.yml`: set it with `convox env set`, the build gets it and no running container does.
- **Every variable the app sets must be declared**, or it disappears at the next deploy without an error and Laravel falls back to its config default (`MAIL_MAILER=log`, an empty Sentry DSN). This includes overrides of image defaults such as `OCTANE_OPTIONS` (see [Sizing](Sizing.md#web-app)): the image value wins silently.
- A KEDA trigger that reads `*FromEnv` (the `mysql` variant in [Queue on SQS](Queue-on-SQS.md)) needs that variable declared by its service.
- `convox env` still lists everything. `convox run` gets the service's variables plus `-e` values.
- Setting or changing the value rolls every pod once. `EnvironmentScope=app` restores the full environment.

---

← [Rack Parameters](Rack-Parameters.md) | [Home](Home.md) · Deploying on Convox | [AWS Pod Identity](AWS-Pod-Identity.md) →
