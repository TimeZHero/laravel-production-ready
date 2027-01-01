Per-service IAM roles with short-lived credentials instead of shared AWS keys.

`convox.yml` passes `AWS_ACCESS_KEY_ID` and `AWS_SECRET_ACCESS_KEY` to every service: long-lived keys shared by all of them. On an AWS rack, [EKS Pod Identity](https://docs.convox.com/reference/primitives/app/service) gives each service its own IAM role with short-lived credentials instead.

1. **Enable it on the rack**, once per rack. It installs the AWS agent that hands credentials to pods. EKS only, default `false`:

   ```bash
   convox rack params set pod_identity_agent_enable=true -r <rack>
   ```

2. **Create an IAM policy** that allows only your bucket, once per environment, outside Convox (Terraform or the AWS console). Convox creates the role, but not the policy.

3. **Attach it to the services that use S3**, usually `app` and `queue`. Timers inherit their service's role.

   ```yaml
   services:
     app:
       accessControl:
         awsPodIdentity:
           policyArns:
             - ${S3_POLICY_ARN}
   ```

   An ARN names a policy; it is not a secret. `${S3_POLICY_ARN}` comes from the app environment (`convox env set`), so one `convox.yml` serves every environment. Convox resolves `${…}` at release time, but its docs don't confirm that for `accessControl`: check it on the first deploy, or write the ARN literally.

4. **Make the keys optional** with an empty default, then leave them unset where Pod Identity is on:

   ```yaml
   environment:
     - AWS_ACCESS_KEY_ID=
     - AWS_SECRET_ACCESS_KEY=
   ```

   Laravel passes `key`/`secret` to the S3 client only when both are non-empty. Otherwise the AWS SDK's default chain picks up the pod's credentials. No app change, as long as `aws/aws-sdk-php` is 3.289.0 or newer.

What to know:

- **Other racks ignore `accessControl`.** Local racks and non-AWS clouds skip the block, so set the keys there. Locally, compose keeps using keys (MinIO, RustFS).
- **The rack parameter is not checked at deploy.** With `pod_identity_agent_enable=false`, Convox still creates the role and links it, the deploy succeeds, and S3 calls fail at runtime for lack of credentials.
- **One role per service.** A service with no S3 access, such as a scheduler whose tasks don't touch files, gets no `accessControl` block.

## Services Outside AWS

Pod Identity works with AWS only. For a service elsewhere that accepts OIDC (Azure, Google Cloud, your own API), a container can get a short-lived token instead of a stored key (rack 3.26.3+, every provider):

```yaml
services:
  app:
    volumeOptions:
      - serviceAccountToken:
          id: warehouse
          audience: warehouse.example.com
          mountPath: /var/run/secrets/warehouse
```

- The token is in `/var/run/secrets/warehouse/token`. Kubernetes renews it, so read the file each time instead of caching its content.
- The other service must trust the cluster's OIDC issuer and the subject `system:serviceaccount:<rack>-<app>:<service>`. DigitalOcean and local racks have no known public issuer.
- In this repo's `convox.yml` the services share `volumeOptions` through an alias: a service with a token needs its own full list.
- `convox run` gets the token only with `--use-service-volume`.

For AWS itself keep Pod Identity: the SDK picks it up without any code.

---

← [Environment Scope](Environment-Scope.md) | [Home](Home.md) · Deploying on Convox | [Queue on SQS](Queue-on-SQS.md) →
