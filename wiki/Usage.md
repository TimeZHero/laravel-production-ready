Nothing here runs on its own: copy the files into your Laravel project and review them for your use case.

1. Copy `Dockerfile` (or `Dockerfile.frankenphp`), `confs/` and `scripts/` into your project root. The build needs all three.
2. Copy `.dockerignore`, `.gitignore` and `.gitattributes` from `editor/` into your project root.
3. Merge the `laravel.test` service from `compose.yaml` into the `compose.yaml` Sail generated. It is an override, not a standalone file: keep your other services (MySQL, Redis, …) as they are.
4. Use `convox.yml` as a starting point for your own: adjust values and add what your project needs.
5. Copy what you want from [`stubs/`](https://github.com/TimeZHero/laravel-production-ready/blob/main/stubs): test defaults ([Testing](Testing.md)), release name ([Environment Variables](Environment-Variables.md)), Larastan ([Tooling](Tooling.md)).
6. Apply the [Application Safeguards](Application-Safeguards.md) and [Trusted Proxies](Trusted-Proxies.md): they live in the app's code, not in these files.
7. Using Composer path repositories? In the `dependencies` stage, `COPY` their folder next to `composer.*`, before `composer install`.

---

[Home](Home.md)
