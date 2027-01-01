On Convox every service runs as a non-root user on a read-only filesystem. `convox.yml` already sets it up. This page covers what changes for the app; local development is not affected.

## Public Files

Store them on S3:

1. Install the driver: `sail composer require league/flysystem-aws-s3-v3 "^3.0" --with-all-dependencies`.
2. Add `FILESYSTEM_DISK=s3` to `environment` in `convox.yml`. Laravel's default is the container's own disk.

The `public` disk works, but each container has its own and loses it on every deploy.

## One-Off Commands

Add `--use-service-volume`, or artisan can't start:

```bash
convox run app --use-service-volume php artisan tinker
```

`convox exec` and timers don't need it.

## Writable Paths

Writing anywhere else fails with `Read-only file system`. Everything here is lost when the container is replaced:

| Path | Used for |
| --- | --- |
| `/tmp` | Uploads and runtime files |
| `/app/storage` | Compiled views, file cache, local disks |
| `/app/bootstrap/cache` | `optimize` |
| `/home/nobody` | Tinker |

For another path, add an `emptyDir` to `volumeOptions` in `convox.yml`. [FrankenPHP](FrankenPHP.md#setup) needs two more.

## What It Protects

| Setting | Effect |
| --- | --- |
| `readOnlyRootFilesystem` | An attacker who runs code in the app can't change it |
| `runAsNonRoot`, `runAsUser`, `runAsGroup` | The container does not start as root, even by mistake |
| `allowPrivilegeEscalation`, `capabilities.drop` | A process can't gain root's powers |
| `seccompProfile` | Blocks kernel calls used to escape the container. Kubernetes leaves it off by default |

## Good to Know

- **Don't use `<<:` in `convox.yml`:** Convox ignores it without an error, and the service loses these settings. Use an alias for each key.
- **Don't run `storage:link` in production:** it fails, and the link is already in the image.

---

← [Sizing](Sizing.md) | [Home](Home.md) | [Deploying on Convox](Deploying-on-Convox.md) →
