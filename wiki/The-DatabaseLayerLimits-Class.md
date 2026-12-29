Contains the governor limits that `DatabaseLayer` checks before an operation spends them, as `DatabaseLayerLimits.GovernorLimit` constants. When an operation would exceed one, it throws a [`DatabaseLayer.LimitException`](./The-DatabaseLayer.LimitException-Class). In tests, pass a constant to [`MockDatabase.Limits`](./The-MockDatabase-Class#limits) to read or set that limit's simulated usage.

Example:

```apex
DatabaseLayer.useMocks();
MockDatabase.Limits.setUsage(DatabaseLayerLimits.DML_STATEMENTS, Limits.getLimitDmlStatements());
DatabaseLayer.Dml.doInsert(new Account(Name = 'Acme'));
// ! DatabaseLayer.LimitException: Too many DML statements: 151
```

## Constants

| Constant                     | Platform limit                            | Exception message                           |
| ---------------------------- | ----------------------------------------- | ------------------------------------------- |
| `AGGREGATE_QUERIES`          | `Limits.getLimitAggregateQueries()`       | `Too many aggregate queries: ...`           |
| `DML_ROWS`                   | `Limits.getLimitDmlRows()`                | `Too many DML rows: ...`                    |
| `DML_STATEMENTS`             | `Limits.getLimitDmlStatements()`          | `Too many DML statements: ...`              |
| `EMAIL_INVOCATIONS`          | `Limits.getLimitEmailInvocations()`       | `Too many Email Invocations: ...`           |
| `FETCH_CALLS_ON_APEX_CURSOR` | `Limits.getLimitFetchCallsOnApexCursor()` | `Too many fetch calls on Apex cursors: ...` |
| `QUERIES`                    | `Limits.getLimitQueries()`                | `Too many SOQL queries: ...`                |
| `QUERY_ROWS`                 | `Limits.getLimitQueryRows()`              | `Too many query rows: ...`                  |

See [What's Checked](./The-DatabaseLayer.LimitException-Class#whats-checked) for the operations that check each limit.
