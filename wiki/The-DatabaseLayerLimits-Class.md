Contains the governor limits that `DatabaseLayer` checks before each operation, as `DatabaseLayerLimits.GovernorLimit` members of `DatabaseLayer.Limits`. When an operation would exceed one, it throws a [`DatabaseLayer.LimitException`](./The-DatabaseLayer.LimitException-Class).

Checks only read usage. In tests, [`MockDatabase.Limits`](./The-MockDatabase-Class#limits) sets simulated usage, and mocked operations add to it.

Example:

```apex
Integer queries = DatabaseLayer.Limits.QUERIES.getUsage();
```

## Limits

| Member                       | Platform limit                            | Exception message                           |
| ---------------------------- | ----------------------------------------- | ------------------------------------------- |
| `AGGREGATE_QUERIES`          | `Limits.getLimitAggregateQueries()`       | `Too many aggregate queries: ...`           |
| `DML_ROWS`                   | `Limits.getLimitDmlRows()`                | `Too many DML rows: ...`                    |
| `DML_STATEMENTS`             | `Limits.getLimitDmlStatements()`          | `Too many DML statements: ...`              |
| `EMAIL_INVOCATIONS`          | `Limits.getLimitEmailInvocations()`       | `Too many Email Invocations: ...`           |
| `FETCH_CALLS_ON_APEX_CURSOR` | `Limits.getLimitFetchCallsOnApexCursor()` | `Too many fetch calls on Apex cursors: ...` |
| `QUERIES`                    | `Limits.getLimitQueries()`                | `Too many SOQL queries: ...`                |
| `QUERY_ROWS`                 | `Limits.getLimitQueryRows()`              | `Too many query rows: ...`                  |

See [What's Checked](./The-DatabaseLayer.LimitException-Class#whats-checked) for the operations that check each limit.

## GovernorLimit Methods

### `getUsage`

Returns how much of the limit the transaction has spent: the simulated usage while a test simulates limits, else the platform's, ex: `Limits.getQueries()`.

- `Integer getUsage()`
