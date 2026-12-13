Keep freshly published (and possibly compromised) releases out of your lock files: Composer, npm and the RoadRunner binary.

## Composer Policies

Composer 2.11 can withhold newly published package versions for a waiting period ([`policy.cooldown`](https://getcomposer.org/doc/06-config.md#cooldown)). Most compromised releases are caught and pulled from Packagist within hours or days, so a short wait keeps them out of your lock file. Add this to your `composer.json`:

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

Then refresh the lock file hash once, because a `policy` change marks `composer.lock` as outdated:

```bash
sail composer update --lock
```

- **Scope** — the cooldown applies when versions are resolved (`update`, `require`). `composer install` from an existing lock file, which is what the Docker build and container startup run, is not affected. A full `composer update` re-checks every locked package, so anything locked less than 1 day ago is downgraded to the newest release outside the window.
- **`"composer": ">=2.11"`** — older Composer versions ignore `policy.cooldown` without a warning and lock the newest release. This constraint makes them fail with a clear error instead. It is a platform package: nothing is downloaded and nothing is checked at runtime. Run Composer through Sail, which uses the version installed in the image.
- **Clock** — the period is measured from Packagist's `published-time`, which package authors cannot backdate.
- **Private registries** — every Composer repository must provide `published-time`, otherwise `update` errors out and names the package. If yours cannot, set [`require-published-time`](https://getcomposer.org/doc/05-repositories.md#require-published-time) to `false` on that repository, or list its packages under `cooldown.ignore`. Path repositories (`packages/`) fall back to the `time` field in each package's `composer.json`, or are let through when there is none.
- **Urgent security fixes** — bypass it for one run with `composer update vendor/package --no-cooldown`. Other policies (security advisories, malware) still apply. Both are blocked by default in Composer 2.11, so no extra config is needed for them.

## npm Cooldown

npm 11.10 has the same waiting period ([`min-release-age`](https://docs.npmjs.com/cli/v11/using-npm/config#min-release-age), in days). Add an `.npmrc` next to `package.json`:

```ini
min-release-age=1
```

And require npm 11.10 in `package.json`:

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

- **Scope** — the cooldown applies when versions are resolved (`npm install <package>`, `npm update`, a missing or outdated `package-lock.json`). `npm ci`, which the Docker build runs, installs the lock file as it is.
- **`devEngines`** — npm before 11.10 prints `Unknown project config "min-release-age"` and installs the newest release anyway. With `onFail: "error"` npm stops with `EBADDEVENGINES` instead (verified with npm 11.9.0). npm releases older than 10.9 ignore `devEngines`. The images ship npm 11, so run npm through Sail.
- **Urgent security fixes** — bypass it for one run with `npm install package@version --min-release-age=0`.

## RoadRunner Binary

The `rr` binary is not a Composer package, so neither `composer.lock` nor the Composer cooldown covers it. The `roadrunner` image copies it from the official image, named in `Dockerfile` as `FROM ghcr.io/roadrunner-server/roadrunner:<tag> AS rr`. Renovate and Dependabot read that line and open the bump; give them the same 1-day cooldown: Renovate `"minimumReleaseAge": "1 day"`, Dependabot `cooldown: default-days: 1` on the `docker` ecosystem. If a project still has an `rr` file in its root, from the older download setup, delete it: Octane runs that file before the image's binary.

---

← [Application Safeguards](Application-Safeguards.md) | [Home](Home.md) · Laravel best practices | [Environment Variables](Environment-Variables.md) →
