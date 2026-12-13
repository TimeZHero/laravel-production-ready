Nothing here runs on its own: copy the files into your Laravel project and review them for your use case.

1. Copy `Dockerfile` (or `Dockerfile.frankenphp`) into your project root.
2. Copy `.dockerignore`, `.gitignore` and `.gitattributes` from `editor/` into your project root.
3. Merge the `laravel.test` service from `compose.yaml` into the `compose.yaml` Sail generated. It is an override, not a standalone file: keep your other services (MySQL, Redis, …) as they are.
4. Use `convox.yml` as a starting point for your own: adjust values and add what your project needs.
5. Using Composer path repositories? In the `dependencies` stage, `COPY` their folder next to `composer.*`, before `composer install`.

---

[Home](Home.md)
