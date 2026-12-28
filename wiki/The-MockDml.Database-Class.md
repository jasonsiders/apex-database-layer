> **Deprecated:** Use the histories and `resetOnRollback` in [`MockDatabase.Dml`](./The-MockDatabase-Class#dml) instead. `snapshot()` has no replacement, since savepoints copy the state themselves. This class will be removed in `v5.0.0`.

Simulates a Salesforce database when mocks are used. The class stores a `MockDml.History` object for each DML method, along with logic to handle savepoint/rollback behavior.

This object is available as a public static property, `MockDml.MockDatabase`. A blank database object is initialized by default. As records are submitted for mock DML over time, the records are then added to the appropriate history object.

Example:

```apex
DatabaseLayer.useMockDml();
Account acc = new Account();

Test.startTest();
DatabaseLayer.Dml.doInsert(acc);
Test.stopTest();

// Access the MockDml.Database's 'inserted' property:
Assert.isTrue(MockDml.MockDatabase.inserted?.wasProcessed(acc), 'Account was not inserted');
// Use this instead, since MockDml.Database will be removed in v5.0.0:
Assert.isTrue(MockDatabase.Dml.INSERTED?.wasProcessed(acc), 'Account was not inserted');
```

---

### Properties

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
      <td>converted</td>
      <td>MockDml.RecordHistory</td>
      <td>A read-only property containing a history object that stores all converted leads during a transaction. Deprecated: use <code>MockDatabase.Dml.CONVERTED</code>. Removed in <code>v5.0.0</code>.</td>
    </tr>
    <tr>
      <td>deleted</td>
      <td>MockDml.RecordHistory</td>
      <td>A read-only property containing a history object that stores all deleted records during a transaction. Deprecated: use <code>MockDatabase.Dml.DELETED</code>. Removed in <code>v5.0.0</code>.</td>
    </tr>
    <tr>
      <td>inserted</td>
      <td>MockDml.RecordHistory</td>
      <td>A read-only property containing a history object that stores all inserted records during a transaction. Deprecated: use <code>MockDatabase.Dml.INSERTED</code>. Removed in <code>v5.0.0</code>.</td>
    </tr>
    <tr>
      <td>published</td>
      <td>MockDml.PlatformEventHistory</td>
      <td>A read-only property containing a history object that stores all published platform events during a transaction. Deprecated: use <code>MockDatabase.Dml.PUBLISHED</code>. Removed in <code>v5.0.0</code>.</td>
    </tr>
    <tr>
      <td>purged</td>
      <td>MockDml.RecordHistory</td>
      <td>A read-only property containing a history object that stores all purged records during a transaction. Deprecated: use <code>MockDatabase.Dml.PURGED</code>. Removed in <code>v5.0.0</code>.</td>
    </tr>
    <tr>
      <td>undeleted</td>
      <td>MockDml.RecordHistory</td>
      <td>A read-only property containing a history object that stores all undeleted records during a transaction. Deprecated: use <code>MockDatabase.Dml.UNDELETED</code>. Removed in <code>v5.0.0</code>.</td>
    </tr>
    <tr>
      <td>updated</td>
      <td>MockDml.RecordHistory</td>
      <td>A read-only property containing a history object that stores all updated records during a transaction. Deprecated: use <code>MockDatabase.Dml.UPDATED</code>. Removed in <code>v5.0.0</code>.</td>
    </tr>
    <tr>
      <td>upserted</td>
      <td>MockDml.RecordHistory</td>
      <td>A read-only property containing a history object that stores all upserted records during a transaction. Deprecated: use <code>MockDatabase.Dml.UPSERTED</code>. Removed in <code>v5.0.0</code>.</td>
    </tr>
    <tr>
      <td>resetOnRollback</td>
      <td>Boolean</td>
      <td>
        This property determines how the database will behave when a rollback occurs.<br><br>
        By default (<code>true</code>), savepoints will store a "snapshot" of the mock database at the time that they were initialized. Rolling back the savepoint will then cause the current <code>MockDatabase</code> to be replaced with that snapshot.<br><br>
        If set to <code>false</code>, the database will "ignore" rollbacks. You'll still be able to reference any records that were processed in the corresponding history object, even if they were rolled back. This may be desirable if you want to see what happened before the rollback occurred, or to improve performance in cases where this isn't needed.<br><br>
        Every <code>MockDml.Database</code>, including a copy from <code>snapshot()</code>, reads and sets <code>MockDatabase.Dml.resetOnRollback</code>, so setting it on a copy changes the live setting.<br><br>
        Deprecated: use <code>MockDatabase.Dml.resetOnRollback</code>. Removed in <code>v5.0.0</code>.
      </td>
    </tr>
  </tbody>
</table>

---

### Methods

#### `snapshot`

> **Deprecated:** There is no replacement, since savepoints copy the mock state themselves. This method will be removed in `v5.0.0`.

- `MockDml.Database snapshot()`

This method returns a copy of the current `MockDatabase`, using JSON-serialization. Changes to this snapshot object will not mutate the database object that generated it, and vice-versa. The exception is `resetOnRollback`, which every copy shares with `MockDatabase.Dml`.

Example:

```apex
MockDml.Database databaseSnapshot = MockDml.MockDatabase.snapshot();
```
