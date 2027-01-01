By default every service receives every variable of the app. This limits each one to what it declares in `convox.yml`.

## Setup

1. Declare every variable the app uses, at the top level or in the service, as `KEY` or `KEY=default`.
2. Turn it on (rack 3.26.2 or newer). It restarts every container once:

   ```bash
   convox apps params set EnvironmentScope=service -a <app>
   ```

To go back, set `EnvironmentScope=app`.

## Good to Know

- **A variable you forget disappears without an error.** Laravel uses its default instead: `MAIL_MAILER=log`, no Sentry. This includes `OCTANE_OPTIONS`.
- **Don't declare `COMPOSER_AUTH`.** Set it with `convox env set`: the build receives it, the containers don't.

---

← [Rack Parameters](Rack-Parameters.md) | [Home](Home.md) | [AWS Pod Identity](AWS-Pod-Identity.md) →
