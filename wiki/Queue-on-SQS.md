A queue worker that scales to zero on SQS with KEDA, and the alternatives for racks without it.

The `queue` service scales to zero with [KEDA](https://keda.sh): no worker while the SQS queue is empty, one as soon as a message arrives, counting jobs already running so a worker is not removed mid-job. `count: 0-1` caps it at one worker. To run more, raise the maximum; `queueLength` is then the backlog each worker covers (`"10"` runs one worker per 10 messages).

Convox does not create the queue. Once per environment, outside Convox:

| Where       | What                                                                                                                                                                    |
| ----------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Queue       | Visibility timeout of at least 90 seconds. On SQS it replaces `retry_after`, so it must exceed `--timeout=60`                                                         |
| Dead letter | Optional. Its `maxReceiveCount` must be above `--tries` (3), or SQS moves a job there before Laravel records it in `failed_jobs`                                        |
| IAM         | `app` and `scheduler` dispatch jobs: `sqs:SendMessage`. `queue` runs them: `sqs:ReceiveMessage`, `sqs:DeleteMessage`, `sqs:ChangeMessageVisibility`, `sqs:GetQueueAttributes` |
| App env     | `convox env set SQS_PREFIX=https://sqs.eu-west-1.amazonaws.com/<account-id> SQS_QUEUE=<queue-name>`                                                                     |

The app needs `aws/aws-sdk-php`. `awsRegion` in the trigger is written out because Convox fills `${…}` only from `convox env`; keep it equal to the queue's region. SQS caps a dispatch delay at 15 minutes, so `->delay()` beyond that throws.

Inspecting jobs:

- **Failed jobs** stay in the `failed_jobs` table: `queue:failed`, `queue:retry` and `queue:flush` work as with any driver.
- **Pending jobs** cannot be listed, only counted: `php artisan queue:monitor sqs:default`, `aws sqs get-queue-attributes`, or CloudWatch `ApproximateNumberOfMessagesVisible`. `queue:clear` purges the queue. Avoid "Poll for messages" in the SQS console: it counts as a delivery and hides the job for the visibility timeout.

**Racks without KEDA** (anything but AWS, or `keda_enable=false`): Convox ignores `scale.autoscale` and runs the minimum of `count`, so `app` stays at one replica and `queue` at zero, with jobs never processed. There, use `scale.targets` on `app` (`cpu: 70`, `memory: 90`), give `queue` `count: 1` without `autoscale`, and set `QUEUE_CONNECTION` to `redis` or `database`, dropping `SQS_PREFIX` and `SQS_QUEUE`.

**Database queue instead of SQS** (undecided, not in `convox.yml`): KEDA's `mysql` scaler can count the `jobs` table instead. It keeps scale-to-zero without SQS, at the cost of one query every 30 seconds (`pollingInterval`), 2,880 a day per queue. The query is a count on the indexed `queue` column, and an awake worker already polls the same table every 3 seconds (`--sleep=3`). A higher `scale.autoscale.pollingInterval` means fewer queries, and the first job then waits longer for its worker.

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

- Running jobs stay in `jobs` until they finish, so they keep their worker. Delayed jobs don't wake it before they are due.
- `passwordFromEnv` reads the worker's own environment, so the password stays out of `convox.yml`. `${DB_*}` must come from `convox env set`, and with [Environment Scope](Environment-Scope.md) the `queue` service must declare `DB_PASSWORD`.
- Needs a database outside the cluster, such as RDS, reachable from the nodes: the rack's network policies keep KEDA away from a containerized `db`.

---

← [AWS Pod Identity](AWS-Pod-Identity.md) | [Home](Home.md) · Deploying on Convox | [Deploy Failure Detection](Deploy-Failure-Detection.md) →
