Represents a single `WHERE` clause element. For example, `WHERE StageName = 'Closed Won'`.

```apex
Soql.Condition condition = new Soql.Condition(
  Opportunity.StageName,
  Soql.Operator.EQUALS,
  'Closed Won'
);
```

Add `Soql.Condition` objects to an existing where via the `addWhere` method. When multiple conditions are present, the query will use `AND` logic to specify that all conditions must be true by default:

```apex
// SELECT Id FROM Opportunity WHERE StageName = 'Closed Won' AND Amount > 1000000
Soql.Condition isClosedWon = new Soql.Condition(
  Opportunity.StageName,
  Soql.Operator.EQUALS,
  'Closed Won'
);
Soql.Condition worthAMil = new Soql.Condition(
  Opportunity.Amount,
  Soql.Operator.GREATER_THAN,
  1000000
);
Soql query = DatabaseLayer.Soql.newQuery(Opportunity.SObjectType)
  ?.addWhere(isClosedWon)
  ?.addWhere(worthAMil)
  ?.toSoql();
```

To use `OR` logic instead, use the [setOuterWhereLogic](./The-Soql.Builder-Class#setOuterWhereLogic) builder method. To use complex or nested logic, use the [Soql.ConditionalLogic](./The-Soql.ConditionalLogic-Class) class.

## String Values

A String value is quoted, ex: `Name = 'Acme'`, unless it starts with `:`, which makes it a bind, ex: `Name = :name`.

By default, a String that looks like a date literal or a DateTime is also left unquoted, so `new Soql.Condition(Account.Name, Soql.EQUALS, 'TODAY')` renders `Name = TODAY`. The [`SoqlQuoteAllStrings`](./DatabaseLayerParameter__mdt#soqlquoteallstrings) parameter turns this off, and the next major version removes it. With the parameter on, a bind must also be only a name, so `':North America'` renders `':North America'`. Pass those values as types instead, which render the same either way:

| Value                                            | Type                                                               | Renders                           |
| ------------------------------------------------ | ------------------------------------------------------------------ | --------------------------------- |
| `Soql.DateLiteral.THIS_FISCAL_QUARTER`           | [`Soql.DateLiteral`](./The-Soql.DateLiteral-Enum)                  | `THIS_FISCAL_QUARTER`             |
| `Soql.RelativeDate.last(30, Soql.DateUnit.DAYS)` | [`Soql.RelativeDateLiteral`](./The-Soql.RelativeDateLiteral-Class) | `LAST_N_DAYS:30`                  |
| `new Soql.InnerQuery(Contact.SObjectType)...`    | [`Soql.InnerQuery`](./The-Soql.InnerQuery-Class)                   | `(SELECT AccountId FROM Contact)` |
| `DateTime.newInstanceGmt(2024, 1, 1)`            | `DateTime`                                                         | `2024-01-01T00:00:00Z`            |

With `IN` or `NOT IN`, a String that starts with `(`, ex: `'(SELECT AccountId FROM Contact)'`, throws a `System.IllegalArgumentException`, whatever the parameter is set to; pass a `Soql.InnerQuery` or a collection instead.

Like `Soql.ConditionalLogic`, the `Soql.Conditional` class implements [Soql.Criteria](./The-Soql.Criteria-Interface) interface, which the framework uses internally to keep things tidy.

---

## Constructors

- `Soql.Condition(String property, Soql.Operator operator, Object value)`
- `Soql.Condition(SObjectField field, Soql.Operator operator, Object value)`
- `Soql.Condition(Soql.ParentField field, Soql.Operator operator, Object value)`
