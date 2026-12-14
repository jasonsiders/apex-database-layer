A SOQL date literal that takes a number, ex: `LAST_N_DAYS:30`. Build one with `Soql.RelativeDate`, then pass it as a condition's value:

```apex
// SELECT Id FROM Opportunity WHERE CloseDate = LAST_N_DAYS:30
Soql soql = DatabaseLayer.Soql.newQuery(Opportunity.SObjectType)
  ?.addWhere(Opportunity.CloseDate, Soql.EQUALS, Soql.RelativeDate.last(30, Soql.DateUnit.DAYS))
  ?.toSoql();
```

| Call                                                   | Renders                |
| ------------------------------------------------------ | ---------------------- |
| `Soql.RelativeDate.last(30, Soql.DateUnit.DAYS)`       | `LAST_N_DAYS:30`       |
| `Soql.RelativeDate.next(2, Soql.DateUnit.QUARTERS)`    | `NEXT_N_QUARTERS:2`    |
| `Soql.RelativeDate.ago(1, Soql.DateUnit.FISCAL_YEARS)` | `N_FISCAL_YEARS_AGO:1` |

Each method takes a whole number and a [`Soql.DateUnit`](./The-Soql.DateUnit-Enum). A null or negative number, or a null unit, throws a [`Soql.InvalidParameterValueException`](./The-Soql.InvalidParameterValueException-Class).

For a date literal that takes no number, ex: `TODAY`, use [`Soql.DateLiteral`](./The-Soql.DateLiteral-Enum).

---

## Methods

`Soql.RelativeDate` returns a `Soql.RelativeDateFactory`, which has these methods:

### `ago`

The one unit that's `count` units before the current one, ex: `N_DAYS_AGO:2`.

- `Soql.RelativeDateLiteral ago(Integer count, Soql.DateUnit unit)`

### `last`

The last `count` units, ex: `LAST_N_DAYS:30`.

- `Soql.RelativeDateLiteral last(Integer count, Soql.DateUnit unit)`

### `next`

The next `count` units, ex: `NEXT_N_QUARTERS:2`.

- `Soql.RelativeDateLiteral next(Integer count, Soql.DateUnit unit)`
