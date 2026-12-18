`DatabaseLayer.Soql` and `DatabaseLayer.Dml` check the transaction's governor limits before each operation. When an operation would exceed a limit, they throw a `DatabaseLayer.LimitException` instead of running it. Unlike the `System.LimitException` the platform would throw, you can catch it, and the rest of the transaction can recover:

```apex
try {
  DatabaseLayer.Dml.doInsert(accounts);
} catch (DatabaseLayer.LimitException error) {
  // ex: "Too many DML statements: 151"
  // Defer the work to an async job instead
}
```

The message uses the platform's wording, so searches for the platform's errors in your logs still match. A query's error also includes the query, as other `Soql` errors do. [Plugins](./The-Plugin-Framework) receive it in `processSoqlError` or `processDmlError`, like any other error.

---

## What's Checked

| Operation                                                                                    | Limits checked                                |
| -------------------------------------------------------------------------------------------- | --------------------------------------------- |
| `query`, `aggregateQuery`, `countQuery`, `getQueryLocator`                                   | SOQL queries                                  |
| [`Soql.Cursor.fetch`](./The-Soql.Cursor-Class)                                               | SOQL queries, and fetch calls on Apex cursors |
| `doConvert`, `doDelete`, `doInsert`, `doUndelete`, `doUpdate`, `doUpsert`, `emptyRecycleBin` | DML statements, and DML rows                  |
| `setSavepoint`, `rollback`, `releaseSavepoint`                                               | DML statements                                |

These aren't checked:

- **`getCursor`**: opening a cursor spends no SOQL query. Each `fetch` spends one, and is checked then.
- **`doPublish`**: events with the _Publish Immediately_ behavior spend a separate limit from events with _Publish After Commit_, and Apex can't read an event's publish behavior.
- **SOQL query rows**: a query's row count isn't known until it runs.

The `Async` and `Immediate` DML methods, for external objects, are checked like the rest of DML. It isn't confirmed that the platform counts them against DML limits.

---

## Mocks

`MockSoql` and `MockDml` spend no real limits, so a mock operation throws only when the transaction's real budget is spent, or when a mock DML operation has more records than the DML rows left. To test your code's handling of this error, have a [`MockSoql.Simulator`](./The-MockSoql.Simulator-Interface) throw one:

```apex
throw new DatabaseLayer.LimitException('Too many SOQL queries: 101');
```
