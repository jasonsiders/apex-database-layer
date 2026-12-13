The units a [`Soql.RelativeDateLiteral`](./The-Soql.RelativeDateLiteral-Class) counts in:

```apex
// LAST_N_FISCAL_QUARTERS:2
Soql.RelativeDateLiteral period = Soql.RelativeDate.last(2, Soql.DateUnit.FISCAL_QUARTERS);
```

---

## Values

- `DAYS`
- `WEEKS`
- `MONTHS`
- `QUARTERS`
- `YEARS`
- `FISCAL_QUARTERS`
- `FISCAL_YEARS`
