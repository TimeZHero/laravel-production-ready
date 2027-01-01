The worker starts with the first job and stops when the queue is empty. This needs [KEDA](https://keda.sh), already on in `rack.json`.

## Setup

1. Install the AWS SDK: `sail composer require aws/aws-sdk-php`.
2. Create an SQS queue per environment, with a visibility timeout of at least 90 seconds.
3. Allow these actions on it, for the app's AWS keys or with [AWS Pod Identity](AWS-Pod-Identity.md):

   | Service | Actions |
   | --- | --- |
   | `app`, `scheduler` | `sqs:SendMessage` |
   | `queue` | `sqs:ReceiveMessage`, `sqs:DeleteMessage`, `sqs:ChangeMessageVisibility`, `sqs:GetQueueAttributes` |

4. Point the app at it:

   ```bash
   convox env set SQS_PREFIX=https://sqs.eu-west-1.amazonaws.com/<account-id> SQS_QUEUE=<queue-name> -a <app>
   ```

5. In another region, change `awsRegion` in `convox.yml` too.

For more workers, raise the maximum of `count`. `queueLength` is how many jobs each one covers.

## Inspect Jobs

- **Failed:** `queue:failed`, `queue:retry` and `queue:flush`, as usual.
- **Pending:** SQS can only count them: `php artisan queue:monitor sqs:<queue-name>`, from the `queue` service or with `sqs:GetQueueAttributes`.

## Good to Know

- **Don't use "Poll for messages" in the SQS console:** it counts as a try and hides the job from the worker.
- **`->delay()` can't exceed 15 minutes.**
- **With a dead-letter queue, set `maxReceiveCount` above 3** (`--tries`), or failed jobs never reach `failed_jobs`.

## Without KEDA

Outside AWS, or with `keda_enable=false`, `queue` would stay at zero and never run a job. In `convox.yml`:

1. Set `QUEUE_CONNECTION` to `redis` or `database`, and remove `SQS_PREFIX` and `SQS_QUEUE`.
2. On `queue`, set `count: 1` and remove `autoscale`.
3. On `app`, replace `autoscale` with `targets`, with `cpu: 70` and `memory: 90`.

## Database Queue Instead of SQS

KEDA can also watch the `jobs` table, with one light query every 30 seconds. Not tried on a rack yet. Set `QUEUE_CONNECTION=database`, remove `SQS_PREFIX` and `SQS_QUEUE`, and replace the trigger of `queue`:

```yaml
autoscale:
  custom:
    - type: mysql
      metadata:
        host: ${DB_HOST}
        port: "3306"
        dbName: ${DB_DATABASE}
        username: ${DB_USERNAME}
        passwordFromEnv: DB_PASSWORD
        query: SELECT COUNT(*) FROM jobs WHERE queue = 'default' AND available_at <= UNIX_TIMESTAMP()
        queryValue: "1"
```

- Set the `DB_*` variables with `convox env set`, and declare `DB_PASSWORD` on `queue`.
- The database must be outside the cluster, such as RDS: KEDA can't reach a containerized one.

---

← [AWS Pod Identity](AWS-Pod-Identity.md) | [Home](Home.md) | [Deploy Failure Detection](Deploy-Failure-Detection.md) →
