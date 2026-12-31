This class extends the `Dml` class, and simulates operations performed `Dml` objects in `@IsTest` context when the framework is configured to use mocks.

The framework automatically uses to a `MockDml` instance for DML operations whenever `DatabaseLayer.Dml` is called after `DatabaseLayer.useMocks()` or `DatabaseLayer.useMockDml()` is called.

Unlike `Dml`, `Dml` objects do not interact with the Salesforce database. Their operations "simulates" a successful DML operation by default, though it's possible to configure DML failures.

Since DML operations do not interact with the Salesforce database, changes processed via `MockDml` cannot be retrieved from the Database using traditional SOQL queries. Instead, callers can read the records that were inserted, updated, etc. from [`MockDatabase.Dml`](./The-MockDatabase-Class#dml).

Here is an example apex test that uses `MockDml`:

```apex
@IsTest
static void someTest() {
  DatabaseLayer.useMocks();
  Account account = new Account();

  Test.startTest();
  DatabaseLayer.Dml.doInsert(account);
  Test.stopTest();

  // The Account wasn't actually inserted, but it appears to be!
  Assert.isNotNull(account?.Id, 'Missing Account Id');
  Assert.isTrue(MockDatabase.Dml.INSERTED.wasProcessed(account?.Id), 'Account was not inserted');
}
```

---

## Properties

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
      <td>CONVERTED</td>
      <td><a href="./The-MockDml.History-Class">MockDml.History</a></td>
      <td>History object that records all <code>Database.LeadConvert</code> objects converted via <code>Dml.doConvert</code>. Deprecated: use <code>MockDatabase.Dml.CONVERTED</code>. Removed in <code>v5.0.0</code>.</td>
    </tr>
    <tr>
      <td>DELETED</td>
      <td><a href="./The-MockDml.History-Class">MockDml.History</a></td>
      <td>History object that records all <code>SObject</code> records deleted via <code>Dml.doDelete</code>. Deprecated: use <code>MockDatabase.Dml.DELETED</code>. Removed in <code>v5.0.0</code>.</td>
    </tr>
    <tr>
      <td>FAILURES</td>
      <td>List&lt;<a href="./The-MockDml.ConditionalFailure-Interface">MockDml.ConditionalFailure</a>&gt;</td>
      <td>Contains logic that runs on each DML operation to determine if a record should result in a DML failure. Deprecated: use <code>MockDatabase.Dml.FAILURES</code>. Removed in <code>v5.0.0</code>.</td>
    </tr>
    <tr>
      <td>INSERTED</td>
      <td><a href="./The-MockDml.History-Class">MockDml.History</a></td>
      <td>History object that records all <code>SObject</code> records inserted via <code>Dml.doInsert</code>. Deprecated: use <code>MockDatabase.Dml.INSERTED</code>. Removed in <code>v5.0.0</code>.</td>
    </tr>
    <tr>
      <td>MockDatabase</td>
      <td><a href="./The-MockDml.Database-Class">MockDml.Database</a></td>
      <td>Simulates a Salesforce database; comprised of history objects, plus some special logic which simulates rollbacks. Deprecated: use the histories and <code>resetOnRollback</code> in <code>MockDatabase.Dml</code>. Removed in <code>v5.0.0</code>.</td>
    </tr>
    <tr>
      <td>PUBLISHED</td>
      <td><a href="./The-MockDml.History-Class">MockDml.History</a></td>
      <td>History object that records all platform events inserted via <code>Dml.doPublish</code>. Deprecated: use <code>MockDatabase.Dml.PUBLISHED</code>. Removed in <code>v5.0.0</code>.</td>
    </tr>
    <tr>
      <td>PURGED</td>
      <td><a href="./The-MockDml.History-Class">MockDml.History</a></td>
      <td>History object that records all <code>SObject</code> records purged from the recycle bin, via <code>Dml.emptyRecycleBin</code>. Deprecated: use <code>MockDatabase.Dml.PURGED</code>. Removed in <code>v5.0.0</code>.</td>
    </tr>
    <tr>
      <td>SAVEPOINTS</td>
      <td><a href="./The-MockDml.SavepointHistory-Class">MockDml.SavepointHistory</a></td>
      <td>History object that records all <code>System.Savepoint</code> records generated via <code>Dml.setSavepoint</code>. Deprecated: use <code>MockDatabase.Dml.SAVEPOINTS</code>. Removed in <code>v5.0.0</code>.</td>
    </tr>
    <tr>
      <td>UNDELETED</td>
      <td><a href="./The-MockDml.History-Class">MockDml.History</a></td>
      <td>History object that records all <code>SObject</code> records undeleted via <code>Dml.doUndelete</code>. Deprecated: use <code>MockDatabase.Dml.UNDELETED</code>. Removed in <code>v5.0.0</code>.</td>
    </tr>
    <tr>
      <td>UPDATED</td>
      <td><a href="./The-MockDml.History-Class">MockDml.History</a></td>
      <td>History object that records all <code>SObject</code> records updated via <code>Dml.doUpdate</code>. Deprecated: use <code>MockDatabase.Dml.UPDATED</code>. Removed in <code>v5.0.0</code>.</td>
    </tr>
    <tr>
      <td>UPSERTED</td>
      <td><a href="./The-MockDml.History-Class">MockDml.History</a></td>
      <td>History object that records all <code>SObject</code> records upserted via <code>Dml.doUpsert</code>. Deprecated: use <code>MockDatabase.Dml.UPSERTED</code>. Removed in <code>v5.0.0</code>.</td>
    </tr>
  </tbody>
</table>

## Methods

**Important:** `MockDml` inherits all of the same methods as its parent `Dml` class, documented [here](./The-Dml-Class#Methods). However, these methods do **not** interact with the database.

### `eraseAllHistories`

> **Deprecated:** Use [`MockDatabase.Dml.eraseAllHistories()`](./The-MockDatabase-Class#dml) instead. This method will be removed in `v5.0.0`.

This static method resets the [MockDml.Database](./The-MockDml.Database-Class) to its original state. All [MockDml.History](./The-MockDml.History-Class) objects will be empty. It also sets `resetOnRollback` back to `true`, which `MockDatabase.Dml.eraseAllHistories()` doesn't.

- `static void eraseAllHistories()`

```apex
DatabaseLayer.useMocks();
DatabaseLayer.Dml.doInsert(new Account());
// Reset the mock database:
MockDatabase.Dml.eraseAllHistories();
Assert.isTrue(MockDatabase.Dml.INSERTED.getAll().isEmpty());
```

### `shouldFail`

> **Deprecated:** Use [`MockDatabase.Dml.shouldFail()`](./The-MockDatabase-Class#dml) instead. This method will be removed in `v5.0.0`.

This static method causes all subsequent DML operations to fail.

- `static void shouldFail()`

```apex
DatabaseLayer.useMocks();
MockDatabase.Dml.shouldFail();
DatabaseLayer.Dml.doInsert(new Account());
// ! Exception thrown: System.DmlException
```

### `shouldFailIf`

> **Deprecated:** Use [`MockDatabase.Dml.shouldFailIf()`](./The-MockDatabase-Class#dml) instead. This method will be removed in `v5.0.0`.

This static method injects a [MockDml.ConditionalFailure](./The-MockDml.ConditionalFailure-Interface) object, which determines if subsequent DML operation(s) should fail.

- `static void shouldFailIf(MockDml.ConditionalFailure failure)`

```apex
DatabaseLayer.useMocks();
// Let's say this object fails whenever an Account is updated:
MockDml.ConditionalFailure logic = new SomeConditionalLogic();
MockDatabase.Dml.shouldFailIf(logic);
// Perform some DML:
Account account = new Account();
Contact contact = new Contact();
// This succeeds, since it's not a DML update:
DatabaseLayer.Dml.doInsert(account);
// This succeeds, since it's not an Account:
DatabaseLayer.Dml.doUpdate(contact);
// This fails, since it's an Account update:
DatabaseLayer.Dml.doUpdate(account);
```

### `shouldSucceed`

> **Deprecated:** Use [`MockDatabase.Dml.shouldSucceed()`](./The-MockDatabase-Class#dml) instead. This method will be removed in `v5.0.0`.

This static method clears the current list of [MockDml.ConditionalFailure](./The-MockDml.ConditionalFailure-Interface) failures. All subsequent DML operation(s) should succeed.

- `static void shouldSucceed()`

```apex
DatabaseLayer.useMocks();
MockDatabase.Dml.shouldFail();
// This should fail:
Database.SaveResult result1 = DatabaseLayer.Dml.doInsert(new Account(), false);
// Now, remove the failure - this should succeed:
MockDatabase.Dml.shouldSucceed();
Database.SaveResult result2 = DatabaseLayer.Dml.doInsert(new Account(), false);
```
