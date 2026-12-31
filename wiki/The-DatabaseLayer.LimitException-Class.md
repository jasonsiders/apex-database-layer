`DatabaseLayer.Soql`, `DatabaseLayer.Dml`, and `DatabaseLayer.Emails` check the transaction's governor limits before each operation. When an operation would exceed a limit, they throw a `DatabaseLayer.LimitException` instead of running it. Unlike the `System.LimitException` the platform would throw, you can catch it, and the rest of the transaction can recover:

```apex
try {
  DatabaseLayer.Dml.doInsert(accounts);
} catch (DatabaseLayer.LimitException error) {
  // ex: "Too many DML statements: 151"
  // Defer the work to an async job instead
}
```

The message uses the platform's wording, so searches for the platform's errors in your logs still match. A query's error also includes the query, as other `Soql` errors do. [Plugins](./The-Plugin-Framework) receive a query's, DML operation's, or email operation's error in `processSoqlError`, `processDmlError`, or `processEmailError`, like any other error. Cursor fetches and savepoints throw it without calling plugins.

---

## Upgrading to v4.4.0

Before v4.4.0, an operation past a limit threw the platform's `System.LimitException`. Nothing could catch it, so the transaction failed and none of its work was saved. A `catch (Exception error)` block now catches the `DatabaseLayer.LimitException` too. If that block doesn't rethrow, the work done before the limit is saved. To keep the old outcome, rethrow it:

```apex
try {
  DatabaseLayer.Dml.doUpdate(records);
} catch (DatabaseLayer.LimitException error) {
  throw error;
} catch (Exception error) {
  // Handle other errors
}
```

---

## What's Checked

| Operation                                                                                          | Limits checked, and added by mocks once simulated                           |
| -------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------- |
| `query`, `aggregateQuery`, `countQuery`, `getQueryLocator`                                         | 1 SOQL query, and 1 aggregate query per relationship subquery               |
| [`Soql.Cursor.fetch`](./The-Soql.Cursor-Class)                                                     | 1 SOQL query, 1 fetch call on Apex cursors, and 1 query row per fetched row |
| `doConvert`, `doDelete`, `doInsert`, `doUndelete`, `doUpdate`, `doUpsert`, `emptyRecycleBin`       | 1 DML statement, and 1 DML row per record                                   |
| `setSavepoint`, `releaseSavepoint`                                                                 | 1 DML statement                                                             |
| [`sendEmail`](./The-Emails-Class#sendemail), [`sendDraftEmail`](./The-Emails-Class#senddraftemail) | 1 email invocation                                                          |
| [`renderEmailTemplate`](./The-Emails-Class#renderemailtemplate)                                    | 1 SOQL query per body                                                       |
| [`renderStoredEmailTemplate`](./The-Emails-Class#renderstoredemailtemplate)                        | 1 SOQL query                                                                |

`sendEmail` and `sendDraftEmail` are checked even with an empty list, since an empty call to either still spends an email invocation. `sendDraftEmail` also throws `Too many emails for request.` for more than 10 drafts in one call, which the platform rejects with an uncatchable `System.LimitException`.

These aren't checked:

- **`getCursor`**: opening a cursor spends no SOQL query. Each `fetch` spends one, and is checked then.
- **`doPublish`**: events with the _Publish Immediately_ behavior spend a separate limit from events with _Publish After Commit_, and Apex can't read an event's publish behavior.
- **SOQL query rows**: a query's row count isn't known until it runs, and past the limit the platform throws an uncatchable `System.LimitException`. A cursor fetch's is known, so `fetch` checks it. Mock queries aren't checked either, and add no rows to simulated usage. To simulate a query that fails, have the mock throw an exception you define with [`withError`](./The-MockSoql.StaticResults-Class#withError).
- **Custom metadata queries**: they spend no SOQL query unless they select long text area fields. Those still fail with the platform's error.
- **DML on an empty list**: it spends no DML statement.
- **`Async` and `Immediate` DML**: DML on external objects spends no DML statements or rows.
- **`reserveMassEmailCapacity`, `reserveSingleEmailCapacity`**: they spend the org's daily email limits, which aren't transaction limits. Past them, the platform throws a catchable `System.HandledException`.
- **`extractInboundEmail`**: it parses in memory, and spends no limits.
- **`rollback`**: past the limit, the platform's uncatchable error fails the transaction, which undoes its work as the rollback would have. A catchable error could let that work be saved instead. Once simulated, each mocked rollback still adds 1 DML statement.

---

## Mocks

By default, mock queries, mock cursor fetches, and mock DML spend no real limits, but are still checked against the transaction's real usage. They throw only when the real budget is spent, or when a mock DML operation or fetch has more records than the rows left. `MockDml` savepoints call the real `Database` methods, so they spend real DML statements, and `setSavepoint` and `releaseSavepoint` check them. `MockEmails` operations are checked like real ones, but spend no email invocations or SOQL queries.

### Simulating Governor Limits

To test how your code handles this error, simulate the transaction's limits with [`MockDatabase.Limits`](./The-MockDatabase-Class#limits). `setUsage` turns simulation on, and sets a limit's usage. Set it to the limit, and the next operation that spends it throws:

```apex
DatabaseLayer.useMocks();
MockDatabase.Limits.setUsage(DatabaseLayer.Limits.EMAIL_INVOCATIONS, Limits.getLimitEmailInvocations());
DatabaseLayer.Emails.sendEmail(emailsToSend);
// ! DatabaseLayer.LimitException: Too many Email Invocations: 11
```

To turn simulation on without setting any usage, call `simulate()`. Each mocked operation adds what [What's Checked](#whats-checked) lists for it. See [`DatabaseLayerLimits`](./The-DatabaseLayerLimits-Class) for each limit, and [`MockDatabase.Limits`](./The-MockDatabase-Class#limits) for when simulation is on.

Without simulation, have a mock throw the error. For queries, throw it from a [`MockSoql.Simulator`](./The-MockSoql.Simulator-Interface). For DML, return it from a [`MockDml.ConditionalFailure`](./The-MockDml.ConditionalFailure-Interface):

```apex
return new DatabaseLayer.LimitException('Too many DML statements: 151');
```

A [`MockEmails.ConditionalFailure`](./The-MockEmails.ConditionalFailure-Interface) returns a `Messaging.SendEmailError` instead of an `Exception`, so for emails, use `setUsage`.
