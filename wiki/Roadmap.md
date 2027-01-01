## Open

- **Load test** to find reference values for `convox.yml` and the PHP-FPM and Octane workers. In particular `pm.max_children = 50`, which can exceed the container's memory ([Sizing](Sizing.md#web-app)).

## On Hold

- **PIE for PHP extensions:** it can't install the ones bundled with PHP, so we would need two installers. Waiting for [mlocati/docker-php-extension-installer#1125](https://github.com/mlocati/docker-php-extension-installer/issues/1125).

---

[Home](Home.md)
