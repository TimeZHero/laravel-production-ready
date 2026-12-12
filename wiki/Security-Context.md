Read-only root, non-root user and dropped capabilities for every container, and what the app has to do differently because of it.

Every service in `convox.yml` runs with a hardened `securityContext`. It is declared once under `x-shared` and aliased by every service. Convox ignores YAML merge keys (`<<:`): a service merged that way silently loses these settings, so alias each key.

| Setting | What it stops |
| --- | --- |
| `readOnlyRootFilesystem: true` | Code execution in the app cannot change the app: no edited `vendor/`, no script injected into `public/build`, no dropped binaries |
| `runAsNonRoot: true`, `runAsUser`/`runAsGroup: 65534` (`nobody`) | Kubernetes refuses to start the pod if the image ever runs as root, e.g. after a Dockerfile regression |
| `allowPrivilegeEscalation: false` | setuid and file-capability binaries cannot raise privileges |
| `capabilities.drop: [ALL]` | A process that still becomes root inside the container gets none of root's powers |
| `seccompProfile: RuntimeDefault` | Blocks kernel calls a web app never makes (`mount`, `unshare`, `bpf`, …), common in container escapes. Docker applies it by default; Kubernetes does not |

**Writable paths.** With a read-only root, only the `emptyDir` volumes can be written:

| Path | Why |
| --- | --- |
| `/tmp` | Uploads, `sys_get_temp_dir()`, the php-fpm socket, nginx and supervisord runtime files |
| `/app/storage` | Logs, compiled views, file cache and sessions, local disks, Octane state |
| `/app/bootstrap/cache` | `optimize` at container start |
| `/home/nobody` (`$HOME`) | Tinker's config and history. Without it Tinker stops with `Writing to directory … is not allowed` |

FrankenPHP also needs `/config` and `/data` (Caddy), as two more `emptyDir` entries.

**Ownership.** The production image keeps the code root-owned. The app user owns only `storage/` and `bootstrap/cache`. Where the root filesystem is writable (a plain `docker run`, another orchestrator), the app still cannot rewrite its own code.

An `emptyDir` belongs to one pod: it survives a container restart and is lost when the pod is replaced. It is disk, not memory, so it does not count against `scale.memory`.

**What changes for the app:**

- **Public files belong on S3.** `public/storage` is linked at build time, so `php artisan storage:link` is not needed (it fails on the read-only root). In local development the entrypoint runs it on boot instead, since `public/` is your bind-mounted project. The `public` disk still works, but each pod has its own and loses it on restart.
- **Run one-off commands with `--use-service-volume`.** `convox run` copies the service's `securityContext` but not its `emptyDir` volumes, so without the flag nothing is writable and artisan cannot boot. `convox exec` into a running process and Convox Timers need nothing.

  ```bash
  convox run app --use-service-volume php artisan tinker
  ```

- **No `composer`, `npm` or code edits in a running container.** They were never a fix that survived the next pod.
- **Files the app writes at runtime outside `storage/` and `bootstrap/cache`** fail with `Read-only file system`. Octane's own ones are handled at build time: RoadRunner's `.rr.yaml` and FrankenPHP's `public/frankenphp-worker.php`.

Local development is unaffected: `compose.yaml` runs the `development` image without any of this. Verified with section T of the verify skill (Docker equivalents, all four engines) and on a Convox local rack.

---

← [Trusted Proxies](Trusted-Proxies.md) | [Home](Home.md) · Laravel best practices | [Production Image](Production-Image.md) →
