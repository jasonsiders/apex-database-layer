This class is used to build query objects. It serves as the foundation for outer `Soql` queries, as well as other "query-like" objects: [`Soql.InnerQuery`](./The-Soql.InnerQuery-Class) and [`Soql.Subquery`](./The-Soql.Subquery-Class).

--

## Methods

### `addBind`

Adds binding variables to the query. Binding variables are used to dynamically insert values into the query.

- `Soql.Builder addBind(Map<String, Object> bindMap)`
- `Soql.Builder addBind(String key, Object value)`
- `Soql.Builder addBind(Soql.Binder binder)`

You rarely need to call this directly. Binds from a `Soql.Binder` or `Soql.InnerQuery` value passed to any WHERE or HAVING method, including conditions nested in a `Soql.ConditionalLogic`, are added automatically. Binds are captured when the criteria are added, so a change made afterward, such as a new condition on that `Soql.ConditionalLogic` or a `Binder.setValue` call, needs `addBind`. A key-only `Soql.Binder` keeps any value already set with `addBind`.

### `addGroupBy`

Adds fields to the GROUP BY clause of the query.

- `Soql.Builder addGroupBy(String fieldName)`
- `Soql.Builder addGroupBy(SObjectField field)`
- `Soql.Builder addGroupBy(Soql.ParentField field)`

### `addHaving`

Adds conditions to the HAVING clause of the query.

- `Soql.Builder addHaving(Soql.Aggregation agg, Soql.Operator operator, Object value)`

### `addSelect`

Adds fields or `Soql.Selectable` objects to the SELECT clause of the query. `Soql.Selectable` types include `Soql.Aggregation`, `Soql.ParentField`, and `Soql.Subquery` objects. A field name that holds a subquery, ex: `Name, (SELECT Id FROM Contacts)`, throws a `System.IllegalArgumentException`: select a subquery as a `Soql.Subquery`, not a String.

- `Soql.Builder addSelect(String fieldName, String alias)`
- `Soql.Builder addSelect(SObjectField field, String alias)`
- `Soql.Builder addSelect(Soql.ParentField field, String alias)`
- `Soql.Builder addSelect(String fieldName)`
- `Soql.Builder addSelect(List<SObjectField> fields)`
- `Soql.Builder addSelect(SObjectField field1, [field2, field3, field4, field5])`
- `Soql.Builder addSelect(List<Soql.Selectable> selectables)`
- `Soql.Builder addSelect(Soql.Selectable selectable1, [selectable2, selectable3, selectable4, selectable5])`

### `addWhere`

Adds conditions to the WHERE clause of the query.

- `Soql.Builder addWhere(Soql.Criteria criteria)`
- `Soql.Builder addWhere(String fieldName, Soql.Operator operator, Object value)`
- `Soql.Builder addWhere(SObjectField field, Soql.Operator operator, Object value)`
- `Soql.Builder addWhere(Soql.ParentField field, Soql.Operator operator, Object value)`

`value` accepts any type, including `null`, a [`Soql.Binder`](./The-Soql.Binder-Class), a [`Soql.InnerQuery`](./The-Soql.InnerQuery-Class), a [`Soql.DateLiteral`](./The-Soql.DateLiteral-Enum), or a [`Soql.RelativeDateLiteral`](./The-Soql.RelativeDateLiteral-Class). Binds from a `Soql.Binder` or `Soql.InnerQuery` are added to the query automatically, when the condition is added, so finish an inner query before you add it. See [String Values](./The-Soql.Condition-Class#string-values) for which Strings are quoted.

### `deselect`

Removes specific fields from the SELECT clause of the query.

- `Soql.Builder deselect(String fieldName)`
- `Soql.Builder deselect(SObjectField field)`
- `Soql.Builder deselect(Soql.ParentField field)`

### `deselectAll`

Removes all fields from the SELECT clause of the query, essentially clearing any previously selected fields.

- `Soql.Builder deselectAll()`

### `addOrderBy`

Adds fields to the ORDER BY clause of the query.

- `Soql.Builder addOrderBy(Soql.SortOrder sortOrder)`
- `Soql.Builder addOrderBy(String fieldName, Soql.SortDirection direction)`
- `Soql.Builder addOrderBy(SObjectField field, Soql.SortDirection direction)`
- `Soql.Builder addOrderBy(Soql.ParentField field, Soql.SortDirection direction)`

### `addRawOrderBy`

Adds a raw ORDER BY clause to the query. This method allows specifying ORDER BY clauses that may include complex expressions or syntax not directly supported by the typed methods.

- `Soql.Builder addRawOrderBy(String rawClause)`

### `reset`

Resets the builder to its default state, clearing all previously set clauses and parameters.

- `Soql.Builder reset()`

### `selectAll`

Selects all fields of the queried object, or of a parent object through its lookups, by querying the schema for its fields. In `USER_MODE` (the default), fields the running user cannot read are omitted, since user-mode SOQL fails on a field the user can't read instead of dropping it. In `SYSTEM_MODE`, every field is selected. The fields are resolved when the query's fields are first read, ex: by `toString` or `query`, so `setAccessLevel` and `setFrom` may be called before or after `selectAll`.

A parent is named by its lookups: up to six tokens, SOQL's limit; its relationship path from the queried object, ex: `'Contact.Account'`; or a `Soql.ParentField` that ends in the lookup. A polymorphic lookup, ex: `Case.OwnerId`, selects the fields SOQL allows on it without `TYPEOF`. A field that isn't a lookup, or a path to a relationship that doesn't exist, throws an `IllegalArgumentException`.

```java
DatabaseLayer.Soql.newQuery(Case.SObjectType)
	?.selectAll() // Subject, Status, ...
	?.selectAll(Case.ContactId) // Contact.Name, Contact.Email, ...
	?.selectAll(Case.ContactId, Contact.AccountId) // Contact.Account.Name, ...
	?.selectAll('CreatedBy'); // CreatedBy.Name, ...
```

- `Soql.Builder selectAll()`
- `Soql.Builder selectAll(SObjectField relationship1)`
- `Soql.Builder selectAll(SObjectField relationship1, SObjectField relationship2)`
- `Soql.Builder selectAll(SObjectField relationship1, SObjectField relationship2, SObjectField relationship3)`
- `Soql.Builder selectAll(SObjectField relationship1, SObjectField relationship2, SObjectField relationship3, SObjectField relationship4)`
- `Soql.Builder selectAll(SObjectField relationship1, SObjectField relationship2, SObjectField relationship3, SObjectField relationship4, SObjectField relationship5)`
- `Soql.Builder selectAll(SObjectField relationship1, SObjectField relationship2, SObjectField relationship3, SObjectField relationship4, SObjectField relationship5, SObjectField relationship6)`
- `Soql.Builder selectAll(Soql.ParentField lookupField)`
- `Soql.Builder selectAll(String relationshipPath)`

### `setAccessLevel`

Sets the access level for the query.

- `Soql.Builder setAccessLevel(System.AccessLevel accessLevel)`

### `setFrom`

Sets the entity from which to query data. Only call this method if you need to override the SObjectType set when constructing the query, via the `DatabaseLayer.Soql.newQuery(SObjectType objectType)` method.

- `Soql.Builder setFrom(SObjectType objectType)`
- `Soql.Builder setFrom(String entityName)`

### `setOuterHavingLogic`

Sets the logical operator (AND/OR) for combining HAVING conditions.

- `Soql.Builder setOuterHavingLogic(Soql.LogicType newLogicType)`

### `setOuterWhereLogic`

Sets the logical operator (AND/OR) for combining WHERE conditions.

- `Soql.Builder setOuterWhereLogic(Soql.LogicType newLogicType)`

### `setWhereCriteria`

Sets the WHERE clause criteria for the query using a ConditionalLogic object. This method allows setting complex criteria structures built from multiple conditions.

- `Soql.Builder setWhereCriteria(Soql.ConditionalLogic criteria)`

### `setHavingCriteria`

Sets the HAVING clause criteria for the query using a ConditionalLogic object. This method allows setting complex criteria structures built from multiple conditions for aggregate queries.

- `Soql.Builder setHavingCriteria(Soql.ConditionalLogic criteria)`

### `setQueryIdentifier`

Assigns an identifier to the query. Callers can use this identifier to distinguish queries from one another, for example in mocks.

- `Soql setQueryIdentifier(String identifier)`

```apex
// In MyClass.cls:
Soql myQuery = DatabaseLayer.Soql
  ?.newQuery(Account.SObjectType)
  ?.setQueryIdentifier('My Account Query')
  ?.toSoql();

// In MyClassTest.cls:
MockSoql.Simulator queryMock = new MyQueryMock();
DatabaseLayer.useMocks().setGlobalMock(queryMock);

private class MyQueryMock implements MockSoql.Simulator {
  public List<Object> simulateQuery(Soql queryToMock) {
    if (queryToMock?.identifier == 'My Account Query') {
      // Do some mocking logic specific to this query
    } else {
      // Do some other mocking logic for other queries...
    }
  }
}
```

### `setRowLimit`

Sets the maximum number of rows to return in the query result.

- `Soql.Builder setRowLimit(Integer rowLimit)`

### `setRowOffset`

Sets the number of rows to skip before starting to return results.

- `Soql.Builder setRowOffset(Integer rowOffset)`

### `setScope`

Sets the scope for the query.

- `Soql.Builder setScope(Soql.Scope scope)`

### `setUsage`

Sets the usage context for the query.

- `Soql.Builder setUsage(Soql.Usage usage)`

### `toInnerQuery`

Explicitly casts the current `Soql.Builder` to a `Soql.InnerQuery` instance. Useful for chaining complex queries.

- `Soql.InnerQuery toInnerQuery()`

### `toSoql`

Explicitly casts the current `Soql.Builder` to a `Soql` instance. Useful for chaining complex queries.

- `Soql toSoql()`

### `toSubquery`

Explicitly casts the current `Soql.Builder` to a `Soql.Subquery` instance. Useful for chaining complex queries.

- `Soql.Subquery toSubquery()`

### `withSecurityEnforced`

> **Deprecated:** `WITH SECURITY_ENFORCED` is not supported in API v68.0+. This method now calls `setAccessLevel(System.AccessLevel.USER_MODE)` and no longer adds a `WITH` clause to the query. Call `setAccessLevel(System.AccessLevel.USER_MODE)` directly instead. This method will be removed in `v5.0.0`.

Sets the query's access level to `USER_MODE`.

- `Soql.Builder withSecurityEnforced()`
