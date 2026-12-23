@IsTest
private class SoqlParserTest {
	static {
		DatabaseLayer.useMocks();
	}

	// **** TESTS **** //
	@IsTest
	private static void shouldRoundTripSimpleQuery() {
		String queryString = 'SELECT Id, AccountId FROM Opportunity WHERE IsClosed = true ORDER BY CloseDate DESC LIMIT 1';

		Test.startTest();
		Soql soql = DatabaseLayer.newSoql(queryString);
		Test.stopTest();

		String result = soql?.toString();
		Assert.areEqual(queryString, result, 'Expected exact query round-trip');
	}

	@IsTest
	private static void shouldPreserveStateAfterMutation() {
		String queryString = 'SELECT Id, AccountId FROM Opportunity WHERE IsClosed = true ORDER BY CloseDate DESC LIMIT 1';
		Soql query = DatabaseLayer.newSoql(queryString);

		Test.startTest();
		query?.addSelect('CloseDate')?.addWhere('Amount', Soql.GREATER_THAN, 100000);
		Test.stopTest();

		String result = query?.toString();
		String expected = 'SELECT Id, AccountId, CloseDate FROM Opportunity WHERE IsClosed = true AND Amount > 100000 ORDER BY CloseDate DESC LIMIT 1';
		Assert.areEqual(expected, result, 'Expected fields and conditions appended after parse');
	}

	@IsTest
	private static void shouldRoundTripOrWhere() {
		String queryString = 'SELECT Id FROM Account WHERE Name = \'Foo\' OR Name = \'Bar\'';

		Test.startTest();
		Soql soql = DatabaseLayer.newSoql(queryString);
		Test.stopTest();

		String result = soql?.toString();
		String expected = 'SELECT Id FROM Account WHERE (Name = \'Foo\' OR Name = \'Bar\')';
		Assert.areEqual(expected, result, 'Expected the top-level OR wrapped in parentheses');
	}

	@IsTest
	private static void shouldRoundTripNestedAndOr() {
		String queryString = 'SELECT Id FROM Contact WHERE (FirstName = \'John\' AND LastName = \'Doe\') OR Email != null';

		Test.startTest();
		Soql soql = DatabaseLayer.newSoql(queryString);
		Test.stopTest();

		String result = soql?.toString();
		String expected = 'SELECT Id FROM Contact WHERE ((FirstName = \'John\' AND LastName = \'Doe\') OR Email != null)';
		Assert.areEqual(expected, result, 'Expected the top-level OR wrapped in parentheses');
	}

	@IsTest
	private static void shouldRoundTripAggregateSelect() {
		String queryString = 'SELECT COUNT(Id), SUM(Amount) totalAmount FROM Opportunity';

		Test.startTest();
		Soql soql = DatabaseLayer.newSoql(queryString);
		Test.stopTest();

		String result = soql?.toString();
		Assert.areEqual(queryString, result, 'Expected exact query round-trip');
	}

	@IsTest
	private static void shouldRoundTripSubqueryInSelect() {
		String queryString = 'SELECT Id, (SELECT Id, LastName FROM Contacts) FROM Account';

		Test.startTest();
		Soql soql = DatabaseLayer.newSoql(queryString);
		Test.stopTest();

		String result = soql?.toString();
		Assert.areEqual(queryString, result, 'Expected exact query round-trip');
	}

	@IsTest
	private static void shouldRoundTripMultiFieldOrderBy() {
		String queryString = 'SELECT Id FROM Account ORDER BY Name ASC, CreatedDate DESC';

		Test.startTest();
		Soql soql = DatabaseLayer.newSoql(queryString);
		Test.stopTest();

		String result = soql?.toString();
		Assert.areEqual(queryString, result, 'Expected exact query round-trip');
	}

	@IsTest
	private static void shouldRoundTripGroupByWithHaving() {
		String queryString = 'SELECT AccountId, COUNT(Id) FROM Opportunity GROUP BY AccountId HAVING COUNT(Id) > 5';

		Test.startTest();
		Soql soql = DatabaseLayer.newSoql(queryString);
		Test.stopTest();

		String result = soql?.toString();
		Assert.areEqual(queryString, result, 'Expected exact query round-trip');
	}

	@IsTest
	private static void shouldRoundTripUsingScope() {
		String queryString = 'SELECT Id FROM Account USING SCOPE MINE';

		Test.startTest();
		Soql soql = DatabaseLayer.newSoql(queryString);
		Test.stopTest();

		String result = soql?.toString();
		Assert.areEqual(queryString, result, 'Expected exact query round-trip');
	}

	@IsTest
	private static void shouldRoundTripWithSecurityEnforced() {
		String queryString = 'SELECT Id FROM Account WITH SECURITY_ENFORCED';

		Test.startTest();
		Soql soql = DatabaseLayer.newSoql(queryString);
		Test.stopTest();

		String result = soql?.toString();
		Assert.areEqual(queryString, result, 'Expected exact query round-trip');
	}

	@IsTest
	private static void shouldRoundTripLimitAndOffset() {
		String queryString = 'SELECT Id FROM Account LIMIT 10 OFFSET 20';

		Test.startTest();
		Soql soql = DatabaseLayer.newSoql(queryString);
		Test.stopTest();

		String result = soql?.toString();
		Assert.areEqual(queryString, result, 'Expected exact query round-trip');
	}

	@IsTest
	private static void shouldRoundTripForUpdate() {
		String queryString = 'SELECT Id FROM Account FOR UPDATE';

		Test.startTest();
		Soql soql = DatabaseLayer.newSoql(queryString);
		Test.stopTest();

		String result = soql?.toString();
		Assert.areEqual(queryString, result, 'Expected exact query round-trip');
	}

	@IsTest
	private static void shouldRoundTripParentFieldNotation() {
		String queryString = 'SELECT Id, Account.Name FROM Contact WHERE Account.Industry = \'Technology\'';

		Test.startTest();
		Soql soql = DatabaseLayer.newSoql(queryString);
		Test.stopTest();

		String result = soql?.toString();
		Assert.areEqual(queryString, result, 'Expected exact query round-trip');
	}

	@IsTest
	private static void shouldRoundTripInList() {
		String queryString = 'SELECT Id FROM Account WHERE Name IN (\'Acme\', \'Salesforce\')';

		Test.startTest();
		Soql soql = DatabaseLayer.newSoql(queryString);
		Test.stopTest();

		String result = soql?.toString();
		Assert.areEqual(queryString, result, 'Expected exact query round-trip');
	}

	@IsTest
	private static void shouldRoundTripInOperatorOnInPrefixedField() {
		// Regression: word-boundary guard must prevent 'IN' matching at position 0 of 'INDUSTRY'
		String queryString = 'SELECT Id FROM Account WHERE Industry IN (\'Technology\', \'Finance\')';

		Test.startTest();
		Soql soql = DatabaseLayer.newSoql(queryString);
		Test.stopTest();

		String result = soql?.toString();
		Assert.areEqual(queryString, result, 'Expected exact query round-trip');
	}

	@IsTest
	private static void shouldRoundTripNestedAndInsideOr() {
		String queryString = 'SELECT Id FROM Opportunity WHERE (Amount > 1000 AND IsClosed = false) OR (Amount > 5000 AND IsClosed = true)';

		Test.startTest();
		Soql soql = DatabaseLayer.newSoql(queryString);
		Test.stopTest();

		String result = soql?.toString();
		String expected = 'SELECT Id FROM Opportunity WHERE ((Amount > 1000 AND IsClosed = false) OR (Amount > 5000 AND IsClosed = true))';
		Assert.areEqual(expected, result, 'Expected the top-level OR wrapped in parentheses');
	}

	@IsTest
	private static void shouldRoundTripAllRows() {
		String queryString = 'SELECT Id FROM Account ALL ROWS';

		Test.startTest();
		Soql soql = DatabaseLayer.newSoql(queryString);
		Test.stopTest();

		String result = soql?.toString();
		Assert.areEqual(queryString, result, 'Expected exact query round-trip');
	}

	@IsTest
	private static void shouldRoundTripDateFilter() {
		String queryString = 'SELECT Id FROM Account WHERE CreatedDate > 2020-01-01';

		Test.startTest();
		Soql soql = DatabaseLayer.newSoql(queryString);
		Test.stopTest();

		String result = soql?.toString();
		Assert.areEqual(queryString, result, 'Expected exact query round-trip');
	}

	@IsTest
	private static void shouldRoundTripBindVariable() {
		String queryString = 'SELECT Id FROM Account WHERE Name = :accountName';

		Test.startTest();
		Soql soql = DatabaseLayer.newSoql(queryString);
		Test.stopTest();

		String result = soql?.toString();
		Assert.areEqual(queryString, result, 'Expected exact query round-trip');
	}

	@IsTest
	private static void shouldRoundTripMultiFieldGroupBy() {
		String queryString = 'SELECT AccountId, StageName, COUNT(Id) FROM Opportunity GROUP BY AccountId, StageName';

		Test.startTest();
		Soql soql = DatabaseLayer.newSoql(queryString);
		Test.stopTest();

		String result = soql?.toString();
		Assert.areEqual(queryString, result, 'Expected exact query round-trip');
	}

	@IsTest
	private static void shouldRoundTripComplexNestedWhere() {
		String queryString = 'SELECT Id FROM Account WHERE (Name = \'test\' AND Industry = \'Tech\') OR (BillingCity = \'SF\' AND BillingState = \'CA\')';

		Test.startTest();
		Soql soql = DatabaseLayer.newSoql(queryString);
		Test.stopTest();

		String result = soql?.toString();
		String expected = 'SELECT Id FROM Account WHERE ((Name = \'test\' AND Industry = \'Tech\') OR (BillingCity = \'SF\' AND BillingState = \'CA\'))';
		Assert.areEqual(expected, result, 'Expected the top-level OR wrapped in parentheses');
	}

	@IsTest
	private static void shouldRoundTripNotInOperator() {
		String queryString = 'SELECT Id FROM Account WHERE Name NOT IN (\'A\', \'B\')';

		Test.startTest();
		Soql soql = DatabaseLayer.newSoql(queryString);
		Test.stopTest();

		String result = soql?.toString();
		Assert.areEqual(queryString, result, 'Expected exact query round-trip');
	}

	@IsTest
	private static void shouldRoundTripMultipleAggregations() {
		String queryString = 'SELECT COUNT(Id) count, AVG(Amount) avgAmount, MAX(Amount) maxAmount FROM Opportunity';

		Test.startTest();
		Soql soql = DatabaseLayer.newSoql(queryString);
		Test.stopTest();

		String result = soql?.toString();
		Assert.areEqual(queryString, result, 'Expected exact query round-trip');
	}

	@IsTest
	private static void shouldRoundTripDateTimeValue() {
		String queryString = 'SELECT Id FROM Account WHERE CreatedDate > 2020-01-01T10:00:00Z';

		Test.startTest();
		Soql soql = DatabaseLayer.newSoql(queryString);
		Test.stopTest();

		String result = soql?.toString();
		Assert.areEqual(queryString, result, 'Expected exact query round-trip');
	}

	@IsTest
	private static void shouldRoundTripNullComparison() {
		String queryString = 'SELECT Id FROM Account WHERE BillingCity = null';

		Test.startTest();
		Soql soql = DatabaseLayer.newSoql(queryString);
		Test.stopTest();

		String result = soql?.toString();
		Assert.areEqual(queryString, result, 'Expected exact query round-trip');
	}

	@IsTest
	private static void shouldRoundTripBooleanComparison() {
		String queryString = 'SELECT Id FROM Opportunity WHERE IsClosed = true';

		Test.startTest();
		Soql soql = DatabaseLayer.newSoql(queryString);
		Test.stopTest();

		String result = soql?.toString();
		Assert.areEqual(queryString, result, 'Expected exact query round-trip');
	}

	@IsTest
	private static void shouldRoundTripGreaterOrEqualFilter() {
		String queryString = 'SELECT Id FROM Opportunity WHERE Amount >= 10000';

		Test.startTest();
		Soql soql = DatabaseLayer.newSoql(queryString);
		Test.stopTest();

		String result = soql?.toString();
		Assert.areEqual(queryString, result, 'Expected exact query round-trip');
	}

	@IsTest
	private static void shouldRoundTripLessOrEqualFilter() {
		String queryString = 'SELECT Id FROM Account WHERE NumberOfEmployees <= 100';

		Test.startTest();
		Soql soql = DatabaseLayer.newSoql(queryString);
		Test.stopTest();

		String result = soql?.toString();
		Assert.areEqual(queryString, result, 'Expected exact query round-trip');
	}

	@IsTest
	private static void shouldRoundTripForReference() {
		String queryString = 'SELECT Id FROM Account FOR REFERENCE';

		Test.startTest();
		Soql soql = DatabaseLayer.newSoql(queryString);
		Test.stopTest();

		String result = soql?.toString();
		Assert.areEqual(queryString, result, 'Expected exact query round-trip');
	}

	@IsTest
	private static void shouldRoundTripForView() {
		String queryString = 'SELECT Id FROM Account FOR VIEW';

		Test.startTest();
		Soql soql = DatabaseLayer.newSoql(queryString);
		Test.stopTest();

		String result = soql?.toString();
		Assert.areEqual(queryString, result, 'Expected exact query round-trip');
	}

	@IsTest
	private static void shouldRoundTripHavingWithAndLogic() {
		String queryString = 'SELECT AccountId, COUNT(Id) FROM Opportunity GROUP BY AccountId HAVING COUNT(Id) > 5 AND Amount > 10000';

		Test.startTest();
		Soql soql = DatabaseLayer.newSoql(queryString);
		Test.stopTest();

		String result = soql?.toString();
		Assert.areEqual(queryString, result, 'Expected exact query round-trip');
	}

	@IsTest
	private static void shouldRoundTripLikeOperator() {
		String queryString = 'SELECT Id FROM Account WHERE Name LIKE \'%Test%\'';

		Test.startTest();
		Soql soql = DatabaseLayer.newSoql(queryString);
		Test.stopTest();

		String result = soql?.toString();
		Assert.areEqual(queryString, result, 'Expected exact query round-trip');
	}

	@IsTest
	private static void shouldRoundTripLikeStartsWith() {
		String queryString = 'SELECT Id FROM Account WHERE Name LIKE \'Test%\'';

		Test.startTest();
		Soql soql = DatabaseLayer.newSoql(queryString);
		Test.stopTest();

		String result = soql?.toString();
		Assert.areEqual(queryString, result, 'Expected STARTS_WITH round-trip');
	}

	@IsTest
	private static void shouldRoundTripLikeEndsWith() {
		String queryString = 'SELECT Id FROM Account WHERE Name LIKE \'%Test\'';

		Test.startTest();
		Soql soql = DatabaseLayer.newSoql(queryString);
		Test.stopTest();

		String result = soql?.toString();
		Assert.areEqual(queryString, result, 'Expected ENDS_WITH round-trip');
	}

	@IsTest
	private static void shouldRoundTripLikeRawNoWildcards() {
		String queryString = 'SELECT Id FROM Account WHERE Name LIKE \'Test\'';

		Test.startTest();
		Soql soql = DatabaseLayer.newSoql(queryString);
		Test.stopTest();

		String result = soql?.toString();
		Assert.areEqual(queryString, result, 'Expected raw LIKE (no wildcards) round-trip');
	}

	@IsTest
	private static void shouldRoundTripLikeWithInnerWildcards() {
		String queryString = 'SELECT Id FROM Account WHERE Name LIKE \'%a_b%c%\'';

		Test.startTest();
		Soql soql = DatabaseLayer.newSoql(queryString);
		Test.stopTest();

		String result = soql?.toString();
		Assert.areEqual(queryString, result, 'Inner wildcards should stay wildcards');
	}

	@IsTest
	private static void shouldRoundTripLikeWithEscapedWildcards() {
		String queryString = 'SELECT Id FROM Account WHERE Name LIKE \'50\\%%\'';

		Test.startTest();
		Soql soql = DatabaseLayer.newSoql(queryString);
		Test.stopTest();

		String result = soql?.toString();
		Assert.areEqual(queryString, result, 'Escaped wildcards should stay escaped once');
	}

	@IsTest
	private static void shouldRoundTripEscapedBackslash() {
		String queryString = 'SELECT Id FROM Account WHERE Name = \'a\\\\b\'';

		Test.startTest();
		Soql soql = DatabaseLayer.newSoql(queryString);
		Test.stopTest();

		String result = soql?.toString();
		Assert.areEqual(queryString, result, 'Escaped backslash should stay escaped once');
	}

	@IsTest
	private static void shouldRoundTripEscapedControlCharacters() {
		String queryString = 'SELECT Id FROM Account WHERE Name = \'x\\ny\\tz\'';

		Test.startTest();
		Soql soql = DatabaseLayer.newSoql(queryString);
		Test.stopTest();

		String result = soql?.toString();
		Assert.areEqual(queryString, result, 'Escaped control characters should stay escaped once');
	}

	@IsTest
	private static void shouldRoundTripEscapesInInList() {
		String queryString = 'SELECT Id FROM Account WHERE Name IN (\'O\\\'Brien\', \'a\\\\\')';

		Test.startTest();
		Soql soql = DatabaseLayer.newSoql(queryString);
		Test.stopTest();

		String result = soql?.toString();
		Assert.areEqual(queryString, result, 'Escapes in list items should stay escaped once');
	}

	@IsTest
	private static void shouldRoundTripLikeEndingInEscapedBackslash() {
		String queryString = 'SELECT Id FROM Account WHERE Name LIKE \'%path\\\\\' LIMIT 1';

		Test.startTest();
		Soql soql = DatabaseLayer.newSoql(queryString);
		Test.stopTest();

		String result = soql?.toString();
		Assert.areEqual(queryString, result, 'The quote after an escaped backslash should close the string');
	}

	@IsTest
	private static void shouldRoundTripEscapedBackslashBeforeAnd() {
		String queryString = 'SELECT Id FROM Account WHERE Name = \'a\\\\\' AND Industry = \'Tech\'';

		Test.startTest();
		Soql soql = DatabaseLayer.newSoql(queryString);
		Test.stopTest();

		String result = soql?.toString();
		Assert.areEqual(queryString, result, 'The AND after an escaped backslash should split the conditions');
	}

	@IsTest
	private static void shouldRoundTripRawLikeThatLooksLikeDateTime() {
		String queryString = 'SELECT Id FROM Account WHERE Name LIKE \'2025-01-01 Ticket_%\'';

		Test.startTest();
		Soql soql = DatabaseLayer.newSoql(queryString);
		Test.stopTest();

		String result = soql?.toString();
		Assert.areEqual(queryString, result, 'A LIKE pattern should stay quoted');
	}

	@IsTest
	private static void shouldRoundTripNotLikeOperator() {
		String queryString = 'SELECT Id FROM Account WHERE Name NOT LIKE \'%Test%\'';

		Test.startTest();
		Soql soql = DatabaseLayer.newSoql(queryString);
		Test.stopTest();

		String result = soql?.toString();
		Assert.areEqual(queryString, result, 'Expected NOT LIKE round-trip');
	}

	@IsTest
	private static void shouldNarrowParsedOrWhenAddingWhere() {
		String queryString = 'SELECT Id FROM Task WHERE Status = \'Completed\' OR Status = \'Deferred\'';
		Soql query = DatabaseLayer.newSoql(queryString);

		Test.startTest();
		query?.addWhere(Task.Priority, Soql.EQUALS, 'High');
		Test.stopTest();

		String result = query?.toString();
		String expected = 'SELECT Id FROM Task WHERE (Status = \'Completed\' OR Status = \'Deferred\') AND Priority = \'High\'';
		Assert.areEqual(expected, result, 'A condition added after parsing should narrow the parsed OR');
	}

	@IsTest
	private static void shouldRoundTripTextThatGrowsWhenUpperCased() {
		String queryString = 'SELECT Id FROM Account WHERE Name = \'Straße\' LIMIT 1';

		Test.startTest();
		Soql soql = DatabaseLayer.newSoql(queryString);
		Test.stopTest();

		String result = soql?.toString();
		Assert.areEqual(queryString, result, 'Expected exact query round-trip');
	}

	@IsTest
	private static void shouldAddOrderByAfterParsingQueryWithoutOrderBy() {
		Soql query = DatabaseLayer.newSoql('SELECT Id FROM Account');

		Test.startTest();
		query?.addOrderBy(Account.Name, Soql.SortDirection.ASCENDING);
		Test.stopTest();

		String result = query?.toString();
		String expected = 'SELECT Id FROM Account ORDER BY Name ASC NULLS LAST';
		Assert.areEqual(expected, result, 'Expected only the added ORDER BY item');
	}

	@IsTest
	private static void shouldRoundTripParenthesisInsideStringLiteral() {
		String queryString = 'SELECT Id FROM Account WHERE (Name = \':)\' OR Name = \'x\')';

		Test.startTest();
		Soql soql = DatabaseLayer.newSoql(queryString);
		Test.stopTest();

		String result = soql?.toString();
		Assert.areEqual(queryString, result, 'A parenthesis inside a string literal should not close the group');
	}

	@IsTest
	private static void shouldParseSymbolOperatorWithoutSpaces() {
		Test.startTest();
		Soql soql = DatabaseLayer.newSoql('SELECT Id FROM Account WHERE Name=\'Acme\'');
		Test.stopTest();

		String result = soql?.toString();
		String expected = 'SELECT Id FROM Account WHERE Name = \'Acme\'';
		Assert.areEqual(expected, result, 'Expected the operator found without spaces around it');
	}

	@IsTest
	private static void shouldParseKeywordAfterNewline() {
		Test.startTest();
		Soql soql = DatabaseLayer.newSoql('SELECT Id\nFROM Account');
		Test.stopTest();

		String result = soql?.toString();
		Assert.areEqual('SELECT Id FROM Account', result, 'Expected FROM found after a newline');
	}

	@IsTest
	private static void shouldGracefullyIgnoreMalformedSubquery() {
		// A subquery without a FROM clause should be silently skipped, leaving other fields intact
		Test.startTest();
		Soql soql = DatabaseLayer.newSoql('SELECT (SELECT Id, Name), Id FROM Account');
		Test.stopTest();

		String result = soql?.toString();
		Assert.areEqual('SELECT Id FROM Account', result, 'Expected malformed subquery to be silently ignored');
	}

	@IsTest
	private static void shouldReturnStringLengthForUnclosedParenthesis() {
		SoqlParser parser = new SoqlParser();

		Test.startTest();
		Integer result = parser?.findMatchingParenthesis('(unclosed text here', 0);
		Test.stopTest();

		Assert.areEqual(19, result, 'Expected string length when no closing parenthesis found');
	}

	@IsTest
	private static void shouldDefaultEqualsForNoOperator() {
		SoqlParser parser = new SoqlParser();

		Test.startTest();
		Soql.Condition condition = parser?.parseCondition('Name');
		Test.stopTest();

		Assert.areEqual('Name', condition?.property, 'Expected field name preserved');
		Assert.areEqual('=', condition?.operator?.toString(), 'Expected default = operator');
		Assert.isNull(condition?.value, 'Expected null value for bare field');
	}

	@IsTest
	private static void shouldParseDecimalLiteral() {
		SoqlParser parser = new SoqlParser();

		Test.startTest();
		Object result = parser?.parseValue('123.45');
		Test.stopTest();

		Assert.areEqual(123.45, (Decimal) result, 'Expected Decimal 123.45');
	}

	@IsTest
	private static void shouldPassThroughSoqlDateLiteral() {
		// SOQL date functions (TODAY, LAST_WEEK, etc.) are not parseable as Date/DateTime
		Test.startTest();
		String result = SoqlParserTest.renderValue('TODAY');
		Test.stopTest();

		Assert.areEqual('TODAY', result, 'Expected unrecognized token rendered as written');
	}

	@IsTest
	private static void shouldPreserveSubqueryInListValue() {
		Test.startTest();
		String result = SoqlParserTest.renderValue('(SELECT Id FROM Account)');
		Test.stopTest();

		Assert.areEqual('(SELECT Id FROM Account)', result, 'Expected subquery rendered as written');
	}

	@IsTest
	private static void shouldKeepOutOfRangeDateAsWritten() {
		// Feb 30 is not a real date; parser should keep it as written rather than throw
		Test.startTest();
		String result = SoqlParserTest.renderValue('2025-02-30');
		Test.stopTest();

		Assert.areEqual('2025-02-30', result, 'Expected unparseable date rendered as written');
	}

	@IsTest
	private static void shouldKeepInvalidDateFormatAsWritten() {
		Test.startTest();
		String result = SoqlParserTest.renderValue('20200615XX');
		Test.stopTest();

		Assert.areEqual('20200615XX', result, 'Expected non-date token rendered as written');
	}

	@IsTest
	private static void shouldKeepNonNumericDateAsWritten() {
		Test.startTest();
		String result = SoqlParserTest.renderValue('XXXX-06-15');
		Test.stopTest();

		Assert.areEqual('XXXX-06-15', result, 'Expected non-numeric year rendered as written');
	}

	@IsTest
	private static void shouldFallbackForUnrecognizedOperator() {
		SoqlParser parser = new SoqlParser();

		Test.startTest();
		Soql.Condition condition = parser?.parseCondition('Name INVALIDOP value');
		Test.stopTest();

		Assert.areEqual('Name INVALIDOP value', condition?.property, 'Expected full string preserved as field');
		Assert.areEqual('=', condition?.operator?.toString(), 'Expected default = operator');
		Assert.isNull(condition?.value, 'Expected null value');
	}

	@IsTest
	private static void shouldRoundTripUnicodeStringLiteral() {
		String queryString = 'SELECT Id FROM Account WHERE Name = \'Ünïcödé\'';

		Test.startTest();
		Soql soql = DatabaseLayer.newSoql(queryString);
		Test.stopTest();

		String result = soql?.toString();
		Assert.areEqual(queryString, result, 'Expected unicode string literal to round-trip');
	}

	@IsTest
	private static void shouldKeepStringLiteralAsWritten() {
		Test.startTest();
		String result = SoqlParserTest.renderValue('\'O\\\'Brien\'');
		Test.stopTest();

		Assert.areEqual('\'O\\\'Brien\'', result, 'Expected string literal rendered as written');
	}

	@IsTest
	private static void shouldHandleDeeplyNestedParentheses() {
		String queryString = 'SELECT Id FROM Account WHERE (((Name = \'test\')))';

		Test.startTest();
		Soql soql = DatabaseLayer.newSoql(queryString);
		Test.stopTest();

		String result = soql?.toString();
		Assert.areEqual(
			'SELECT Id FROM Account WHERE Name = \'test\'',
			result,
			'Expected redundant parentheses to simplify'
		);
	}

	@IsTest
	private static void shouldRoundTripRelativeDateLiterals() {
		List<String> literals = new List<String>{
			'YESTERDAY',
			'TODAY',
			'TOMORROW',
			'LAST_WEEK',
			'THIS_WEEK',
			'NEXT_WEEK',
			'LAST_MONTH',
			'THIS_MONTH',
			'NEXT_MONTH',
			'LAST_90_DAYS',
			'NEXT_90_DAYS',
			'LAST_QUARTER',
			'THIS_QUARTER',
			'NEXT_QUARTER',
			'LAST_YEAR',
			'THIS_YEAR',
			'NEXT_YEAR',
			'LAST_FISCAL_QUARTER',
			'THIS_FISCAL_QUARTER',
			'NEXT_FISCAL_QUARTER',
			'LAST_FISCAL_YEAR',
			'THIS_FISCAL_YEAR',
			'NEXT_FISCAL_YEAR',
			'LAST_N_DAYS:30',
			'NEXT_N_DAYS:30',
			'N_DAYS_AGO:30',
			'LAST_N_WEEKS:2',
			'NEXT_N_WEEKS:2',
			'N_WEEKS_AGO:2',
			'LAST_N_MONTHS:3',
			'NEXT_N_MONTHS:3',
			'N_MONTHS_AGO:3',
			'LAST_N_QUARTERS:2',
			'NEXT_N_QUARTERS:2',
			'N_QUARTERS_AGO:2',
			'LAST_N_YEARS:1',
			'NEXT_N_YEARS:1',
			'N_YEARS_AGO:1',
			'LAST_N_FISCAL_QUARTERS:2',
			'NEXT_N_FISCAL_QUARTERS:2',
			'N_FISCAL_QUARTERS_AGO:2',
			'LAST_N_FISCAL_YEARS:1',
			'NEXT_N_FISCAL_YEARS:1',
			'N_FISCAL_YEARS_AGO:1'
		};
		List<String> queries = SoqlParserTest.initCloseDateQueries(literals);

		Test.startTest();
		List<String> results = SoqlParserTest.roundTrip(queries);
		Test.stopTest();

		Assert.areEqual(queries, results, 'Date literal was not preserved');
	}

	@IsTest
	private static void shouldRoundTripValuesAsWritten() {
		DatabaseLayerTestUtils.passLiteralsThrough();
		List<String> queries = SoqlParserTest.initVerbatimQueries();

		Test.startTest();
		List<String> results = SoqlParserTest.roundTrip(queries);
		Test.stopTest();

		Assert.areEqual(queries, results, 'Value was not rendered as written');
	}

	@IsTest
	private static void shouldRoundTripValuesAsWrittenWhenQuotingAllStrings() {
		DatabaseLayerTestUtils.quoteAllStrings();
		List<String> queries = SoqlParserTest.initVerbatimQueries();

		Test.startTest();
		List<String> results = SoqlParserTest.roundTrip(queries);
		Test.stopTest();

		Assert.areEqual(queries, results, 'Value was not rendered as written');
	}

	@IsTest
	private static void shouldThrowQueryExceptionOnParseFailure() {
		SoqlParser parser = new SoqlParser();
		Soql soql = DatabaseLayer.newSoql('SELECT Id FROM Account');

		Test.startTest();
		try {
			parser?.parse(soql, null);
			Assert.fail('Did not throw a System.QueryException');
		} catch (System.QueryException expected) {
			// As expected...
		}
		Test.stopTest();
	}

	@IsTest
	private static void shouldThrowQueryExceptionForUnknownScope() {
		Test.startTest();
		try {
			DatabaseLayer.newSoql('SELECT Id FROM Account USING SCOPE NOWHERE');
			Assert.fail('Did not throw a System.QueryException');
		} catch (System.QueryException expected) {
			// As expected...
		}
		Test.stopTest();
	}

	@IsTest
	private static void shouldKeepUnknownFunctionAsField() {
		String queryString = 'SELECT Id, toLabel(StageName) FROM Opportunity';

		Test.startTest();
		Soql soql = DatabaseLayer.newSoql(queryString);
		Test.stopTest();

		String result = soql?.toString();
		Assert.areEqual(queryString, result, 'Expected the function call kept as a field');
	}

	// **** HELPER **** //
	/**
	 * @description Builds a query that filters on each date literal
	 * @param literals The date literals, ex: `TODAY`
	 * @return The query strings, in order
	 */
	private static List<String> initCloseDateQueries(List<String> literals) {
		List<String> queries = new List<String>{};
		for (String literal : literals) {
			queries?.add('SELECT Id FROM Opportunity WHERE CloseDate = ' + literal);
		}
		return queries;
	}

	/**
	 * @description Queries whose values must render as written, whatever `SoqlQuoteAllStrings` is set to
	 * @return The query strings
	 */
	private static List<String> initVerbatimQueries() {
		return new List<String>{
			'SELECT Id FROM Account WHERE Name = \'TODAY\'',
			'SELECT Id FROM Account WHERE Name IN (\'LAST_N_DAYS:30\', \'2024-01-01T00:00:00Z\')',
			'SELECT Id FROM Opportunity WHERE CloseDate = TODAY',
			'SELECT Id FROM Opportunity WHERE CloseDate = LAST_N_DAYS:30',
			'SELECT Id FROM Account WHERE Id IN (SELECT AccountId FROM Contact)',
			'SELECT Id FROM Account WHERE Name = :name',
			'SELECT Id FROM User WHERE LastName = :name\nAND IsActive = true',
			'SELECT Id FROM Account WHERE Name LIKE :pattern',
			'SELECT Id FROM Opportunity WHERE Amount IN (1, 2)',
			'SELECT Id FROM Account WHERE Name IN (\'A\', :name)',
			'SELECT Id FROM Opportunity WHERE CloseDate = 2025-02-30',
			'SELECT Id FROM Opportunity WHERE CloseDate = 20200615XX',
			'SELECT Id FROM Opportunity WHERE CloseDate = XXXX-06-15',
			'SELECT Id FROM Opportunity WHERE CloseDate = 2025-AB-15',
			'SELECT Id FROM Account WHERE Name = \':foo\'',
			'SELECT Id FROM Account WHERE Name IN (\':foo\', :name)',
			'SELECT Id FROM Account WHERE Name LIKE \':foo%\'',
			'SELECT Id FROM Account WHERE Name LIKE \'%:foo%\'',
			'SELECT Id FROM Account WHERE Name LIKE \'%:foo\'',
			'SELECT Id FROM Account WHERE Name = \'(SELECT Id FROM Account)\'',
			'SELECT Id FROM Account WHERE Name = \'(Old) Account\''
		};
	}

	/**
	 * @description Parses a value token, then renders the parsed value as text
	 * @param token The raw value token, ex: `TODAY`
	 * @return The parsed value, rendered
	 */
	private static String renderValue(String token) {
		Object value = new SoqlParser()?.parseValue(token);
		return String.valueOf(value);
	}

	/**
	 * @description Parses each query string, then renders it back
	 * @param queries The query strings
	 * @return The rendered queries, in order
	 */
	private static List<String> roundTrip(List<String> queries) {
		List<String> results = new List<String>{};
		for (String queryString : queries) {
			String result = DatabaseLayer.newSoql(queryString)?.toString();
			results?.add(result);
		}
		return results;
	}
}
