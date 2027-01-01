Gives each service its own short-lived AWS credentials, instead of keys shared by all of them. AWS racks only.

## Setup

1. Enable it on the rack:

   ```bash
   convox rack params set pod_identity_agent_enable=true -r <rack>
   ```

2. Create an IAM policy that allows only your bucket, and set its ARN. For [SQS](Queue-on-SQS.md), create one per row of its table in the same way:

   ```bash
   convox env set S3_POLICY_ARN=<arn> -a <app>
   ```

3. In `convox.yml`, attach each policy to the services that need it. S3: usually `app` and `queue`. SQS: all three:

   ```yaml
   services:
     app:
       accessControl:
         awsPodIdentity:
           policyArns:
             - ${S3_POLICY_ARN}
   ```

4. Make the keys optional, and leave them unset:

   ```yaml
   environment:
     - AWS_ACCESS_KEY_ID=
     - AWS_SECRET_ACCESS_KEY=
   ```

Needs `aws/aws-sdk-php` 3.289.0 or newer.

## Good to Know

- **Skipping step 1 gives no error:** the deploy succeeds and S3 calls fail later.
- **Check `${S3_POLICY_ARN}` on the first deploy:** Convox does not document that it works there. If it doesn't, write the ARN in the file.
- **Other racks and local development** ignore this: keep using keys there.

## Services Outside AWS

For a service that accepts OIDC (Azure, Google Cloud, your own API), a container can read a short-lived token from a file. Rack 3.26.3 or newer, on any cloud:

```yaml
services:
  app:
    volumeOptions:
      - serviceAccountToken:
          id: warehouse
          audience: warehouse.example.com
          mountPath: /var/run/secrets/warehouse
```

1. Add the entry to a full copy of `volumeOptions`: in `convox.yml` the services share one list.
2. On the other side, trust the cluster's OIDC issuer and the subject `system:serviceaccount:<rack>-<app>:<service>`.
3. Read `/var/run/secrets/warehouse/token` every time you need it: Kubernetes keeps renewing it.

DigitalOcean and local racks have no known public issuer.

---

← [Environment Scope](Environment-Scope.md) | [Home](Home.md) | [Queue on SQS](Queue-on-SQS.md) →
