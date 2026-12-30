The `MockDatabase` class stores the state of every mock module: DML histories and failures, sent emails and email failures, the query and duplicate simulators, custom permission grants, Custom Metadata mocks, and simulated governor limit usage. Each module's state reads like a namespace, ex: `MockDatabase.Dml.INSERTED`.

```apex
@IsTest
static void shouldApproveDiscount() {
    DatabaseLayer.useMocks();
    Opportunity opp = (Opportunity) new MockRecord(Opportunity.SObjectType)?.withId()?.toSObject();
    MockDatabase.Soql.setGlobalMock()?.withResults(new List<Opportunity>{ opp });
    MockDatabase.Permissions.grant('Can_Approve_Discounts');

    Test.startTest();
    DiscountService.approve(opp?.Id);
    Test.stopTest();

    Assert.isTrue(MockDatabase.Dml.UPDATED.wasProcessed(opp), 'Discount was not approved');
    Assert.isTrue(MockDatabase.Emails.SENT.wasSentTo('approvals@example.com'), 'Did not notify approvals');
}
```

The `MockDatabase` class is only available in test contexts (`@IsTest`). For examples of each module, see [Mocking DML Operations](./Mocking-DML-Operations), [Mocking Emails](./Mocking-Emails), [Mocking SOQL Queries](./Mocking-SOQL-Queries), [Mocking Duplicate Rules](./Mocking-Duplicate-Rules), [Mocking Custom Permissions](./Mocking-Custom-Permissions), and [Mocking Custom Metadata Records](./Mocking-Custom-Metadata-Records).

Read each member from `MockDatabase` when you use it, rather than keeping a reference: [`reset()`](#reset) replaces every module's state, and `MockDatabase.Dml.eraseAllHistories()` and rollbacks replace the DML histories.

---

## Properties

All properties are static and read-only.

<table>
  <thead>
    <tr>
      <th>Property Name</th>
      <th>Data Type</th>
      <th>Details</th>
    </tr>
  </thead>
  <tbody>
    <tr>
      <td>Dml</td>
      <td><code>MockDml.State</code></td>
      <td>Each DML operation's history, the DML failures, and the savepoints. See <a href="#dml">Dml</a>.</td>
    </tr>
    <tr>
      <td>Emails</td>
      <td><code>MockEmails.State</code></td>
      <td>Each email that sent, and the email failures. See <a href="#emails">Emails</a>.</td>
    </tr>
    <tr>
      <td>Soql</td>
      <td><code>MockSoql.State</code></td>
      <td>The simulator for every query without one of its own. See <a href="#soql">Soql</a>.</td>
    </tr>
    <tr>
      <td>Duplicates</td>
      <td><code>MockDuplicates.State</code></td>
      <td>The simulator that each duplicate check asks. See <a href="#duplicates">Duplicates</a>.</td>
    </tr>
    <tr>
      <td>Permissions</td>
      <td><code>MockPermissions.State</code></td>
      <td>Each custom permission's grants and revokes. See <a href="#permissions">Permissions</a>.</td>
    </tr>
    <tr>
      <td>Cmdt</td>
      <td><code>MockCmdt.State</code></td>
      <td>Each Custom Metadata Type's mock records. See <a href="#cmdt">Cmdt</a>.</td>
    </tr>
    <tr>
      <td>Limits</td>
      <td><code>MockDatabase.LimitState</code></td>
      <td>Simulated governor limit usage, which <code>DatabaseLayer</code>'s limit checks read once simulation is on. See <a href="#limits">Limits</a>.</td>
    </tr>
  </tbody>
</table>

## Methods

### `reset`

Returns every module's mock state and configuration to how it is at the start of a test:

- DML histories, failures, and savepoints
- Sent emails and email failures
- The global query simulator, and the duplicate simulator
- Custom permission grants and revokes
- Custom Metadata mocks: removes every [`MockCmdt.Repository`](./The-MockCmdt.Repository-Class) from `Cmdt`'s cache, so each type's next `DatabaseLayer.Cmdt.ofType` call retrieves its records
- Both `resetOnRollback` flags
- Limit simulation, which it turns off, and simulated usage, which it zeroes

It doesn't change whether `DatabaseLayer` uses mocks.

- `static void reset()`

```apex
DatabaseLayer.useMocks();
MockDatabase.Dml.shouldFail();
MockDatabase.Permissions.grant('Can_Approve_Discounts');
MockDatabase.reset();
// DML succeeds again, and the permission is no longer granted:
DatabaseLayer.Dml.doInsert(new Account(Name = 'Acme'));
Assert.isFalse(DatabaseLayer.Permissions.hasPermission('Can_Approve_Discounts'), 'Kept the grant');
```

---

## Savepoints and Rollbacks

With mocks, `DatabaseLayer.Dml.setSavepoint()` copies the mock state that each `resetOnRollback` flag covers, and `DatabaseLayer.Dml.rollback(savepoint)` restores that copy:

| State                                                                          | Restored on rollback                                                                          |
| ------------------------------------------------------------------------------ | --------------------------------------------------------------------------------------------- |
| DML histories, ex: `MockDatabase.Dml.INSERTED`                                 | When `MockDatabase.Dml.resetOnRollback` is `true`, the default                                |
| Sent emails and draft results, in `MockDatabase.Emails.SENT`                   | When `MockDatabase.Emails.resetOnRollback` is `true`. It's `false` by default until `v5.0.0`. |
| Failures, savepoints, simulators, permission grants, and Custom Metadata mocks | Never                                                                                         |
| Simulated limit usage                                                          | Never, like the platform's usage                                                              |

Each savepoint reads the flags when it's set, so set them first. Rolling back a released savepoint restores nothing.

```apex
DatabaseLayer.useMocks();
MockDatabase.Emails.resetOnRollback = true;
System.Savepoint savepoint = DatabaseLayer.Dml.setSavepoint();
DatabaseLayer.Dml.doInsert(new Account(Name = 'Acme'));
DatabaseLayer.Emails.sendEmail(emailsToSend);
DatabaseLayer.Dml.rollback(savepoint);
Assert.isTrue(MockDatabase.Dml.INSERTED.getAll().isEmpty(), 'Kept the insert');
Assert.isTrue(MockDatabase.Emails.SENT.getAll().isEmpty(), 'Kept the emails');
```

---

## Dml

`MockDatabase.Dml` is a `MockDml.State`. [`MockDml`](./The-MockDml-Class) records each operation in its histories, and checks each record against its failures.

<table>
  <thead>
    <tr>
      <th>Member</th>
      <th>Data Type</th>
      <th>Details</th>
    </tr>
  </thead>
  <tbody>
    <tr>
      <td>CONVERTED</td>
      <td><a href="./The-MockDml.History-Class">MockDml.History</a></td>
      <td>Leads converted via <code>Dml.doConvert</code>.</td>
    </tr>
    <tr>
      <td>DELETED</td>
      <td><a href="./The-MockDml.History-Class">MockDml.History</a></td>
      <td>Records deleted via <code>Dml.doDelete</code>.</td>
    </tr>
    <tr>
      <td>INSERTED</td>
      <td><a href="./The-MockDml.History-Class">MockDml.History</a></td>
      <td>Records inserted via <code>Dml.doInsert</code>.</td>
    </tr>
    <tr>
      <td>PUBLISHED</td>
      <td><a href="./The-MockDml.History-Class">MockDml.History</a></td>
      <td>Platform events published via <code>Dml.doPublish</code>.</td>
    </tr>
    <tr>
      <td>PURGED</td>
      <td><a href="./The-MockDml.History-Class">MockDml.History</a></td>
      <td>Records purged from the recycle bin via <code>Dml.emptyRecycleBin</code>.</td>
    </tr>
    <tr>
      <td>UNDELETED</td>
      <td><a href="./The-MockDml.History-Class">MockDml.History</a></td>
      <td>Records undeleted via <code>Dml.doUndelete</code>.</td>
    </tr>
    <tr>
      <td>UPDATED</td>
      <td><a href="./The-MockDml.History-Class">MockDml.History</a></td>
      <td>Records updated via <code>Dml.doUpdate</code>.</td>
    </tr>
    <tr>
      <td>UPSERTED</td>
      <td><a href="./The-MockDml.History-Class">MockDml.History</a></td>
      <td>Records upserted via <code>Dml.doUpsert</code>.</td>
    </tr>
    <tr>
      <td>FAILURES</td>
      <td>List&lt;<a href="./The-MockDml.ConditionalFailure-Interface">MockDml.ConditionalFailure</a>&gt;</td>
      <td>Checked against every record, in order. The first one that returns an error fails the record.</td>
    </tr>
    <tr>
      <td>SAVEPOINTS</td>
      <td><a href="./The-MockDml.SavepointHistory-Class">MockDml.SavepointHistory</a></td>
      <td>Every savepoint set since the test started, or since the last <code>reset()</code>, so tests can check which were released or rolled back.</td>
    </tr>
    <tr>
      <td>resetOnRollback</td>
      <td>Boolean</td>
      <td><code>true</code> by default, so a rollback restores the histories like a real database. Set it to <code>false</code> to skip the copy each savepoint takes.</td>
    </tr>
    <tr>
      <td><code>void eraseAllHistories()</code></td>
      <td></td>
      <td>Resets every history to empty.</td>
    </tr>
    <tr>
      <td><code>void shouldFail()</code></td>
      <td></td>
      <td>Replaces any other failures, so every DML operation fails with a <code>System.DmlException</code>.</td>
    </tr>
    <tr>
      <td><code>void shouldFailIf(MockDml.ConditionalFailure failure)</code></td>
      <td></td>
      <td>Adds a failure to <code>FAILURES</code>.</td>
    </tr>
    <tr>
      <td><code>void shouldSucceed()</code></td>
      <td></td>
      <td>Clears <code>FAILURES</code>, so every DML operation succeeds.</td>
    </tr>
  </tbody>
</table>

```apex
DatabaseLayer.useMocks();
Account account = new Account(Name = 'Acme');
DatabaseLayer.Dml.doInsert(account);
Assert.isTrue(MockDatabase.Dml.INSERTED.wasProcessed(account), 'Did not insert the account');
MockDatabase.Dml.shouldFail();
DatabaseLayer.Dml.doUpdate(account);
// ! System.DmlException
```

---

## Emails

`MockDatabase.Emails` is a `MockEmails.State`. [`MockEmails`](./The-MockEmails-Class) records each email and draft that sent, and checks each [attempt](./The-MockEmails.Attempt-Class) against its failures. Build a failure's error with [`MockEmails.initError`](./The-MockEmails-Class#initerror).

<table>
  <thead>
    <tr>
      <th>Member</th>
      <th>Data Type</th>
      <th>Details</th>
    </tr>
  </thead>
  <tbody>
    <tr>
      <td>SENT</td>
      <td><a href="./The-MockEmails.EmailHistory-Class">MockEmails.EmailHistory</a></td>
      <td>Every email and draft that sent, and each draft's result.</td>
    </tr>
    <tr>
      <td>FAILURES</td>
      <td>List&lt;<a href="./The-MockEmails.ConditionalFailure-Interface">MockEmails.ConditionalFailure</a>&gt;</td>
      <td>Checked against every attempt, in order. The first one that returns an error fails the attempt.</td>
    </tr>
    <tr>
      <td>resetOnRollback</td>
      <td>Boolean</td>
      <td><code>false</code> by default until <code>v5.0.0</code>, so a rollback keeps the emails sent after the savepoint. Set it to <code>true</code> to remove them, and the draft results recorded after it, like the platform, which never sends an email that a rollback undoes.</td>
    </tr>
    <tr>
      <td><code>void eraseHistory()</code></td>
      <td></td>
      <td>Clears every email and draft from <code>SENT</code>.</td>
    </tr>
    <tr>
      <td><code>void shouldFail()</code></td>
      <td></td>
      <td>Replaces any other failures, so every email operation fails with an <code>UNKNOWN_EXCEPTION</code> error.</td>
    </tr>
    <tr>
      <td><code>void shouldFailIf(MockEmails.ConditionalFailure failure)</code></td>
      <td></td>
      <td>Adds a failure to <code>FAILURES</code>.</td>
    </tr>
    <tr>
      <td><code>void shouldSucceed()</code></td>
      <td></td>
      <td>Clears <code>FAILURES</code>, so every email operation succeeds.</td>
    </tr>
  </tbody>
</table>

```apex
DatabaseLayer.useMocks();
DatabaseLayer.Emails.sendEmail(emailsToSend);
Assert.isTrue(MockDatabase.Emails.SENT.wasSentTo('jdoe@example.com'), 'Did not email Jane');
MockDatabase.Emails.shouldFail();
DatabaseLayer.Emails.sendEmail(emailsToSend);
// ! System.EmailException
```

---

## Soql

`MockDatabase.Soql` is a `MockSoql.State`. It stores the simulator for every [`MockSoql`](./The-MockSoql-Class) query that has none of its own from the query's [`setMock()`](./The-MockSoql-Class#setmock). Without either, queries return an empty list.

<table>
  <thead>
    <tr>
      <th>Member</th>
      <th>Data Type</th>
      <th>Details</th>
    </tr>
  </thead>
  <tbody>
    <tr>
      <td><code>setGlobalMock(MockSoql.Simulator simulator)</code></td>
      <td><a href="./The-MockSoql.Simulator-Interface">MockSoql.Simulator</a></td>
      <td>Sets the simulator for every query without one of its own, and returns it.</td>
    </tr>
    <tr>
      <td><code>setGlobalMock()</code></td>
      <td><a href="./The-MockSoql.StaticResults-Class">MockSoql.StaticResults</a></td>
      <td>Sets a new <code>MockSoql.StaticResults</code> as the global simulator, and returns it for method chaining.</td>
    </tr>
  </tbody>
</table>

```apex
DatabaseLayer.useMocks();
Account account = (Account) new MockRecord(Account.SObjectType)?.withId()?.toSObject();
MockDatabase.Soql.setGlobalMock()?.withResults(new List<Account>{ account });
```

---

## Duplicates

`MockDatabase.Duplicates` is a `MockDuplicates.State`. [`MockDuplicates`](./The-MockDuplicates-Class) asks its simulator for each record's result.

<table>
  <thead>
    <tr>
      <th>Member</th>
      <th>Data Type</th>
      <th>Details</th>
    </tr>
  </thead>
  <tbody>
    <tr>
      <td>simulator</td>
      <td><a href="./The-MockDuplicates.Simulator-Interface">MockDuplicates.Simulator</a></td>
      <td>(Read-only) The simulator that returns each record's result. A <a href="./The-MockDuplicates.BaseSimulator-Class">MockDuplicates.BaseSimulator</a> that finds no duplicates, unless a test sets its own.</td>
    </tr>
    <tr>
      <td><code>setMock(MockDuplicates.Simulator simulator)</code></td>
      <td><a href="./The-MockDuplicates.Simulator-Interface">MockDuplicates.Simulator</a></td>
      <td>Sets a custom simulator, and returns it.</td>
    </tr>
    <tr>
      <td><code>setMock()</code></td>
      <td><a href="./The-MockDuplicates.BaseSimulator-Class">MockDuplicates.BaseSimulator</a></td>
      <td>Returns the current <code>BaseSimulator</code>, with the results already configured on it. If a custom simulator is set, replaces it with a new <code>BaseSimulator</code>.</td>
    </tr>
  </tbody>
</table>

```apex
DatabaseLayer.useMocks();
MockDatabase.Duplicates.setMock()?.withResults(Account.SObjectType)?.addRule()?.addMatch()?.addRecord();
```

---

## Permissions

`MockDatabase.Permissions` is a `MockPermissions.State`. [`MockPermissions`](./The-MockPermissions-Class) checks its grants and revokes, instead of the running user's real permissions. See [Behavior](./The-MockPermissions-Class#behavior) for how calls combine.

<table>
  <thead>
    <tr>
      <th>Member</th>
      <th>Data Type</th>
      <th>Details</th>
    </tr>
  </thead>
  <tbody>
    <tr>
      <td><code>grant(String permissionName)</code><br><code>grant(String permissionName, User user)</code><br><code>grant(String permissionName, List&lt;User&gt; users)</code></td>
      <td>void</td>
      <td>Grants a custom permission to the specified user(s). If no users are specified, grants it to the running user.</td>
    </tr>
    <tr>
      <td><code>grantToAll(String permissionName)</code></td>
      <td>void</td>
      <td>Grants a custom permission to all users, overriding any previous user-specific grants or revokes.</td>
    </tr>
    <tr>
      <td><code>revoke(String permissionName)</code><br><code>revoke(String permissionName, User user)</code><br><code>revoke(String permissionName, List&lt;User&gt; users)</code></td>
      <td>void</td>
      <td>Revokes a custom permission from the specified user(s). If no users are specified, revokes it from the running user.</td>
    </tr>
    <tr>
      <td><code>revokeFromAll(String permissionName)</code></td>
      <td>void</td>
      <td>Revokes a custom permission from all users, overriding any previous user-specific grants or revokes.</td>
    </tr>
  </tbody>
</table>

```apex
DatabaseLayer.useMocks();
MockDatabase.Permissions.grant('Can_Approve_Discounts');
Assert.isTrue(DatabaseLayer.Permissions.hasPermission('Can_Approve_Discounts'), 'Not granted');
```

---

## Cmdt

`MockDatabase.Cmdt` is a `MockCmdt.State`. It puts a [`MockCmdt.Repository`](./The-MockCmdt.Repository-Class) in `Cmdt`'s cache for each mocked Custom Metadata Type, which `DatabaseLayer.Cmdt.ofType` then returns. This works without `DatabaseLayer.useMocks()`.

<table>
  <thead>
    <tr>
      <th>Member</th>
      <th>Data Type</th>
      <th>Details</th>
    </tr>
  </thead>
  <tbody>
    <tr>
      <td><code>mock(SObjectType objectType)</code></td>
      <td><a href="./The-MockCmdt.Repository-Class">MockCmdt.Repository</a></td>
      <td>Returns the type's mock repository, with no records until you add them. If the type already has one, returns it, with the records added earlier.</td>
    </tr>
    <tr>
      <td><code>reset(SObjectType objectType)</code></td>
      <td>void</td>
      <td>Removes the type's repository, so the next <code>DatabaseLayer.Cmdt.ofType</code> call retrieves its records again.</td>
    </tr>
  </tbody>
</table>

```apex
MySetting__mdt setting = new MySetting__mdt(DeveloperName = 'Setting_One', Value__c = 'Test Value');
MockDatabase.Cmdt.mock(MySetting__mdt.SObjectType)?.add(setting);
```

---

## Limits

`MockDatabase.Limits` is a `MockDatabase.LimitState`. It stores simulated usage for each governor limit that `DatabaseLayer` checks, as one `MockDatabase.SimulatedLimit` per limit, ex: `MockDatabase.Limits.QUERIES`.

<table>
  <thead>
    <tr>
      <th>Member</th>
      <th>Data Type</th>
      <th>Details</th>
    </tr>
  </thead>
  <tbody>
    <tr>
      <td><code>simulate()</code></td>
      <td>void</td>
      <td>Makes <code>DatabaseLayer</code>'s limit checks read and add to the simulated usage, instead of the platform's, for real and mock operations alike. Off by default until <code>v5.0.0</code>, since it fails tests that run more mock operations than the platform allows, ex: 151 mock inserts in a loop. <code>reset()</code> turns it off.</td>
    </tr>
    <tr>
      <td><code>AGGREGATE_QUERIES</code></td>
      <td><code>MockDatabase.SimulatedLimit</code></td>
      <td>Aggregate queries, checked against <code>Limits.getLimitAggregateQueries()</code>. Past it: <code>Too many aggregate queries: ...</code></td>
    </tr>
    <tr>
      <td><code>DML_ROWS</code></td>
      <td><code>MockDatabase.SimulatedLimit</code></td>
      <td>DML rows, checked against <code>Limits.getLimitDmlRows()</code>. Past it: <code>Too many DML rows: ...</code></td>
    </tr>
    <tr>
      <td><code>DML_STATEMENTS</code></td>
      <td><code>MockDatabase.SimulatedLimit</code></td>
      <td>DML statements, checked against <code>Limits.getLimitDmlStatements()</code>. Past it: <code>Too many DML statements: ...</code></td>
    </tr>
    <tr>
      <td><code>EMAIL_INVOCATIONS</code></td>
      <td><code>MockDatabase.SimulatedLimit</code></td>
      <td>Email invocations, checked against <code>Limits.getLimitEmailInvocations()</code>. Past it: <code>Too many Email Invocations: ...</code></td>
    </tr>
    <tr>
      <td><code>FETCH_CALLS_ON_APEX_CURSOR</code></td>
      <td><code>MockDatabase.SimulatedLimit</code></td>
      <td>Fetch calls on Apex cursors, checked against <code>Limits.getLimitFetchCallsOnApexCursor()</code>. Past it: <code>Too many fetch calls on Apex cursors: ...</code></td>
    </tr>
    <tr>
      <td><code>QUERIES</code></td>
      <td><code>MockDatabase.SimulatedLimit</code></td>
      <td>SOQL queries, checked against <code>Limits.getLimitQueries()</code>. Past it: <code>Too many SOQL queries: ...</code></td>
    </tr>
    <tr>
      <td><code>QUERY_ROWS</code></td>
      <td><code>MockDatabase.SimulatedLimit</code></td>
      <td>Query rows, checked against <code>Limits.getLimitQueryRows()</code>. Past it: <code>Too many query rows: ...</code></td>
    </tr>
  </tbody>
</table>

Once simulation is on, each operation spends what its limit check checks:

| Operation                                                                                    | Spends                                                                             |
| -------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------- |
| `query`, `aggregateQuery`, `countQuery`, `getQueryLocator`                                   | 1 `QUERIES`, and 1 `AGGREGATE_QUERIES` per relationship subquery                   |
| [`Soql.Cursor.fetch`](./The-Soql.Cursor-Class)                                               | 1 `QUERIES`, 1 `FETCH_CALLS_ON_APEX_CURSOR`, and the fetched count in `QUERY_ROWS` |
| `doConvert`, `doDelete`, `doInsert`, `doUndelete`, `doUpdate`, `doUpsert`, `emptyRecycleBin` | 1 `DML_STATEMENTS`, and 1 `DML_ROWS` per record                                    |
| `setSavepoint`, `releaseSavepoint`                                                           | 1 `DML_STATEMENTS`                                                                 |
| `sendEmail`, `sendDraftEmail`                                                                | 1 `EMAIL_INVOCATIONS`                                                              |
| `renderEmailTemplate`                                                                        | 1 `QUERIES` per body                                                               |
| `renderStoredEmailTemplate`                                                                  | 1 `QUERIES`                                                                        |

Operations that aren't [checked](./The-DatabaseLayer.LimitException-Class#whats-checked) spend nothing. Rollbacks don't restore usage, like the platform's.

```apex
DatabaseLayer.useMocks();
MockDatabase.Limits.simulate();
DatabaseLayer.Dml.doInsert(new List<Account>{ new Account(Name = 'A'), new Account(Name = 'B') });
Assert.areEqual(1, MockDatabase.Limits.DML_STATEMENTS.getUsage(), 'Wrong statements');
Assert.areEqual(2, MockDatabase.Limits.DML_ROWS.getUsage(), 'Wrong rows');
// Spend every query, so the next one throws:
MockDatabase.Limits.QUERIES.setUsage(Limits.getLimitQueries());
DatabaseLayer.Soql.newQuery(Account.SObjectType)?.query();
// ! DatabaseLayer.LimitException: Too many SOQL queries: 101
```

### SimulatedLimit

<table>
  <thead>
    <tr>
      <th>Method</th>
      <th>Return Type</th>
      <th>Details</th>
    </tr>
  </thead>
  <tbody>
    <tr>
      <td><code>getUsage()</code></td>
      <td>Integer</td>
      <td>The limit's simulated usage, or <code>0</code> if nothing spent it.</td>
    </tr>
    <tr>
      <td><code>setUsage(Integer usage)</code></td>
      <td>void</td>
      <td>Turns on simulation, and sets the limit's simulated usage, ex: to the limit, so the next operation that spends it throws a <a href="./The-DatabaseLayer.LimitException-Class">DatabaseLayer.LimitException</a>.</td>
    </tr>
  </tbody>
</table>

To test how your code handles the error, see [Simulating Governor Limits](./The-DatabaseLayer.LimitException-Class#simulating-governor-limits).
