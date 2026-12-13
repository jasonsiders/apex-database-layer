The SOQL date literals that take no number, ex: `TODAY`. Pass one as a condition's value:

```apex
// SELECT Id FROM Opportunity WHERE CloseDate = THIS_FISCAL_QUARTER
Soql soql = DatabaseLayer.Soql.newQuery(Opportunity.SObjectType)
  ?.addWhere(Opportunity.CloseDate, Soql.EQUALS, Soql.DateLiteral.THIS_FISCAL_QUARTER)
  ?.toSoql();
```

For a date literal that takes a number, ex: `LAST_N_DAYS:30`, use [`Soql.RelativeDate`](./The-Soql.RelativeDateLiteral-Class).

---

## Values

- `YESTERDAY`
- `TODAY`
- `TOMORROW`
- `LAST_WEEK`
- `THIS_WEEK`
- `NEXT_WEEK`
- `LAST_MONTH`
- `THIS_MONTH`
- `NEXT_MONTH`
- `LAST_QUARTER`
- `THIS_QUARTER`
- `NEXT_QUARTER`
- `LAST_YEAR`
- `THIS_YEAR`
- `NEXT_YEAR`
- `LAST_FISCAL_QUARTER`
- `THIS_FISCAL_QUARTER`
- `NEXT_FISCAL_QUARTER`
- `LAST_FISCAL_YEAR`
- `THIS_FISCAL_YEAR`
- `NEXT_FISCAL_YEAR`
- `LAST_90_DAYS`
- `NEXT_90_DAYS`
