Wait one day before installing a new release: most compromised packages are removed by then.

## Composer

1. In `composer.json`:

   ```json
   {
       "require": {
           "composer": ">=2.11"
       },
       "config": {
           "policy": {
               "cooldown": {
                   "period": "1 day"
               }
           }
       }
   }
   ```

2. Refresh the lock file:

   ```bash
   sail composer update --lock
   ```

To install an urgent fix: `sail composer update vendor/package --no-cooldown`.

## npm

1. Add to `.npmrc`, next to `package.json`:

   ```ini
   min-release-age=1
   ```

2. In `package.json`:

   ```json
   {
       "devEngines": {
           "packageManager": {
               "name": "npm",
               "version": ">=11.10.0",
               "onFail": "error"
           }
       }
   }
   ```

To install an urgent fix: `sail npm install package@version --min-release-age=0`.

## Docker Images

Base images and the RoadRunner binary are versioned in the `Dockerfile`. Let a bot update them, with the same wait:

- **Renovate:** `"minimumReleaseAge": "1 day"`
- **Dependabot:** `cooldown: default-days: 1` on the `docker` ecosystem

## Good to Know

- **The minimum versions are required:** older Composer and npm ignore the cooldown and install the newest release. Run both through Sail.
- **A full `composer update` can downgrade** a package locked less than a day ago.
- **Private Composer repositories must provide `published-time`**, or `update` fails. If yours can't, set [`require-published-time`](https://getcomposer.org/doc/05-repositories.md#require-published-time) to `false` on it.
- **Delete an old `rr` file from the project root:** Octane runs it instead of the image's.

---

← [Trusted Proxies](Trusted-Proxies.md) | [Home](Home.md) | [Environment Variables](Environment-Variables.md) →
