@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveRunAs,PMD.CyclomaticComplexity')
@IsTest
private class SoqlParserTest {
	@IsTest
	private static void shouldRoundTripSimpleQuery() {
		DatabaseLayer.useMocks();
		String queryStr = 'SELECT Id, AccountId FROM Opportunity WHERE IsClosed = true ORDER BY CloseDate DESC LIMIT 1';
		Soql soql = DatabaseLayer.newSoql(queryStr);

		Test.startTest();
		String result = soql?.toString();
		Test.stopTest();

		Assert.areEqual(queryStr, result, 'Expected exact query round-trip');
	}

	@IsTest
	private static void shouldPreserveStateAfterMutation() {
		DatabaseLayer.useMocks();
		String queryStr = 'SELECT Id, AccountId FROM Opportunity WHERE IsClosed = true ORDER BY CloseDate DESC LIMIT 1';
		Soql query = DatabaseLayer.newSoql(queryStr);
		query.addSelect('CloseDate');
		query.addWhere('Amount', Soql.GREATER_THAN, 100000);

		Test.startTest();
		String result = query?.toString();
		Test.stopTest();

		String expected = 'SELECT Id, AccountId, CloseDate FROM Opportunity WHERE IsClosed = true AND Amount > 100000 ORDER BY CloseDate DESC LIMIT 1';
		Assert.areEqual(expected, result, 'Expected fields and conditions appended after parse');
	}

	@IsTest
	private static void shouldRoundTripOrWhere() {
		DatabaseLayer.useMocks();
		String queryStr = 'SELECT Id FROM Account WHERE Name = \'Foo\' OR Name = \'Bar\'';
		Soql soql = DatabaseLayer.newSoql(queryStr);

		Test.startTest();
		String result = soql?.toString();
		Test.stopTest();

		String expected = 'SELECT Id FROM Account WHERE (Name = \'Foo\' OR Name = \'Bar\')';
		Assert.areEqual(expected, result, 'Expected the top-level OR wrapped in parentheses');
	}

	@IsTest
	private static void shouldRoundTripNestedAndOr() {
		DatabaseLayer.useMocks();
		String queryStr = 'SELECT Id FROM Contact WHERE (FirstName = \'John\' AND LastName = \'Doe\') OR Email != null';
		Soql soql = DatabaseLayer.newSoql(queryStr);

		Test.startTest();
		String result = soql?.toString();
		Test.stopTest();

		String expected = 'SELECT Id FROM Contact WHERE ((FirstName = \'John\' AND LastName = \'Doe\') OR Email != null)';
		Assert.areEqual(expected, result, 'Expected the top-level OR wrapped in parentheses');
	}

	@IsTest
	private static void shouldRoundTripAggregateSelect() {
		DatabaseLayer.useMocks();
		String queryStr = 'SELECT COUNT(Id), SUM(Amount) totalAmount FROM Opportunity';
		Soql soql = DatabaseLayer.newSoql(queryStr);

		Test.startTest();
		String result = soql?.toString();
		Test.stopTest();

		Assert.areEqual(queryStr, result, 'Expected exact query round-trip');
	}

	@IsTest
	private static void shouldRoundTripSubqueryInSelect() {
		DatabaseLayer.useMocks();
		String queryStr = 'SELECT Id, (SELECT Id, LastName FROM Contacts) FROM Account';
		Soql soql = DatabaseLayer.newSoql(queryStr);

		Test.startTest();
		String result = soql?.toString();
		Test.stopTest();

		Assert.areEqual(queryStr, result, 'Expected exact query round-trip');
	}

	@IsTest
	private static void shouldRoundTripMultiFieldOrderBy() {
		DatabaseLayer.useMocks();
		String queryStr = 'SELECT Id FROM Account ORDER BY Name ASC, CreatedDate DESC';
		Soql soql = DatabaseLayer.newSoql(queryStr);

		Test.startTest();
		String result = soql?.toString();
		Test.stopTest();

		Assert.areEqual(queryStr, result, 'Expected exact query round-trip');
	}

	@IsTest
	private static void shouldRoundTripGroupByWithHaving() {
		DatabaseLayer.useMocks();
		String queryStr = 'SELECT AccountId, COUNT(Id) FROM Opportunity GROUP BY AccountId HAVING COUNT(Id) > 5';
		Soql soql = DatabaseLayer.newSoql(queryStr);

		Test.startTest();
		String result = soql?.toString();
		Test.stopTest();

		Assert.areEqual(queryStr, result, 'Expected exact query round-trip');
	}

	@IsTest
	private static void shouldRoundTripUsingScope() {
		DatabaseLayer.useMocks();
		String queryStr = 'SELECT Id FROM Account USING SCOPE MINE';
		Soql soql = DatabaseLayer.newSoql(queryStr);

		Test.startTest();
		String result = soql?.toString();
		Test.stopTest();

		Assert.areEqual(queryStr, result, 'Expected exact query round-trip');
	}

	@IsTest
	private static void shouldRoundTripWithSecurityEnforced() {
		DatabaseLayer.useMocks();
		String queryStr = 'SELECT Id FROM Account WITH SECURITY_ENFORCED';
		Soql soql = DatabaseLayer.newSoql(queryStr);

		Test.startTest();
		String result = soql?.toString();
		Test.stopTest();

		Assert.areEqual(queryStr, result, 'Expected exact query round-trip');
	}

	@IsTest
	private static void shouldRoundTripLimitAndOffset() {
		DatabaseLayer.useMocks();
		String queryStr = 'SELECT Id FROM Account LIMIT 10 OFFSET 20';
		Soql soql = DatabaseLayer.newSoql(queryStr);

		Test.startTest();
		String result = soql?.toString();
		Test.stopTest();

		Assert.areEqual(queryStr, result, 'Expected exact query round-trip');
	}

	@IsTest
	private static void shouldRoundTripForUpdate() {
		DatabaseLayer.useMocks();
		String queryStr = 'SELECT Id FROM Account FOR UPDATE';
		Soql soql = DatabaseLayer.newSoql(queryStr);

		Test.startTest();
		String result = soql?.toString();
		Test.stopTest();

		Assert.areEqual(queryStr, result, 'Expected exact query round-trip');
	}

	@IsTest
	private static void shouldRoundTripParentFieldNotation() {
		DatabaseLayer.useMocks();
		String queryStr = 'SELECT Id, Account.Name FROM Contact WHERE Account.Industry = \'Technology\'';
		Soql soql = DatabaseLayer.newSoql(queryStr);

		Test.startTest();
		String result = soql?.toString();
		Test.stopTest();

		Assert.areEqual(queryStr, result, 'Expected exact query round-trip');
	}

	@IsTest
	private static void shouldRoundTripInList() {
		DatabaseLayer.useMocks();
		String queryStr = 'SELECT Id FROM Account WHERE Name IN (\'Acme\', \'Salesforce\')';
		Soql soql = DatabaseLayer.newSoql(queryStr);

		Test.startTest();
		String result = soql?.toString();
		Test.stopTest();

		Assert.areEqual(queryStr, result, 'Expected exact query round-trip');
	}

	@IsTest
	private static void shouldRoundTripInOperatorOnInPrefixedField() {
		// Regression: word-boundary guard must prevent 'IN' matching at position 0 of 'INDUSTRY'
		DatabaseLayer.useMocks();
		String queryStr = 'SELECT Id FROM Account WHERE Industry IN (\'Technology\', \'Finance\')';
		Soql soql = DatabaseLayer.newSoql(queryStr);

		Test.startTest();
		String result = soql?.toString();
		Test.stopTest();

		Assert.areEqual(queryStr, result, 'Expected exact query round-trip');
	}

	@IsTest
	private static void shouldRoundTripNestedAndInsideOr() {
		DatabaseLayer.useMocks();
		String queryStr = 'SELECT Id FROM Opportunity WHERE (Amount > 1000 AND IsClosed = false) OR (Amount > 5000 AND IsClosed = true)';
		Soql soql = DatabaseLayer.newSoql(queryStr);

		Test.startTest();
		String result = soql?.toString();
		Test.stopTest();

		String expected = 'SELECT Id FROM Opportunity WHERE ((Amount > 1000 AND IsClosed = false) OR (Amount > 5000 AND IsClosed = true))';
		Assert.areEqual(expected, result, 'Expected the top-level OR wrapped in parentheses');
	}

	@IsTest
	private static void shouldRoundTripAllRows() {
		DatabaseLayer.useMocks();
		String queryStr = 'SELECT Id FROM Account ALL ROWS';
		Soql soql = DatabaseLayer.newSoql(queryStr);

		Test.startTest();
		String result = soql?.toString();
		Test.stopTest();

		Assert.areEqual(queryStr, result, 'Expected exact query round-trip');
	}

	@IsTest
	private static void shouldRoundTripDateFilter() {
		DatabaseLayer.useMocks();
		String queryStr = 'SELECT Id FROM Account WHERE CreatedDate > 2020-01-01';
		Soql soql = DatabaseLayer.newSoql(queryStr);

		Test.startTest();
		String result = soql?.toString();
		Test.stopTest();

		Assert.areEqual(queryStr, result, 'Expected exact query round-trip');
	}

	@IsTest
	private static void shouldRoundTripBindVariable() {
		DatabaseLayer.useMocks();
		String queryStr = 'SELECT Id FROM Account WHERE Name = :accountName';
		Soql soql = DatabaseLayer.newSoql(queryStr);

		Test.startTest();
		String result = soql?.toString();
		Test.stopTest();

		Assert.areEqual(queryStr, result, 'Expected exact query round-trip');
	}

	@IsTest
	private static void shouldRoundTripMultiFieldGroupBy() {
		DatabaseLayer.useMocks();
		String queryStr = 'SELECT AccountId, StageName, COUNT(Id) FROM Opportunity GROUP BY AccountId, StageName';
		Soql soql = DatabaseLayer.newSoql(queryStr);

		Test.startTest();
		String result = soql?.toString();
		Test.stopTest();

		Assert.areEqual(queryStr, result, 'Expected exact query round-trip');
	}

	@IsTest
	private static void shouldRoundTripComplexNestedWhere() {
		DatabaseLayer.useMocks();
		String queryStr = 'SELECT Id FROM Account WHERE (Name = \'test\' AND Industry = \'Tech\') OR (BillingCity = \'SF\' AND BillingState = \'CA\')';
		Soql soql = DatabaseLayer.newSoql(queryStr);

		Test.startTest();
		String result = soql?.toString();
		Test.stopTest();

		String expected = 'SELECT Id FROM Account WHERE ((Name = \'test\' AND Industry = \'Tech\') OR (BillingCity = \'SF\' AND BillingState = \'CA\'))';
		Assert.areEqual(expected, result, 'Expected the top-level OR wrapped in parentheses');
	}

	@IsTest
	private static void shouldRoundTripNotInOperator() {
		DatabaseLayer.useMocks();
		String queryStr = 'SELECT Id FROM Account WHERE Name NOT IN (\'A\', \'B\')';
		Soql soql = DatabaseLayer.newSoql(queryStr);

		Test.startTest();
		String result = soql?.toString();
		Test.stopTest();

		Assert.areEqual(queryStr, result, 'Expected exact query round-trip');
	}

	@IsTest
	private static void shouldRoundTripMultipleAggregations() {
		DatabaseLayer.useMocks();
		String queryStr = 'SELECT COUNT(Id) count, AVG(Amount) avgAmount, MAX(Amount) maxAmount FROM Opportunity';
		Soql soql = DatabaseLayer.newSoql(queryStr);

		Test.startTest();
		String result = soql?.toString();
		Test.stopTest();

		Assert.areEqual(queryStr, result, 'Expected exact query round-trip');
	}

	@IsTest
	private static void shouldRoundTripDateTimeValue() {
		DatabaseLayer.useMocks();
		String queryStr = 'SELECT Id FROM Account WHERE CreatedDate > 2020-01-01T10:00:00Z';
		Soql soql = DatabaseLayer.newSoql(queryStr);

		Test.startTest();
		String result = soql?.toString();
		Test.stopTest();

		Assert.areEqual(queryStr, result, 'Expected exact query round-trip');
	}

	@IsTest
	private static void shouldRoundTripNullComparison() {
		DatabaseLayer.useMocks();
		String queryStr = 'SELECT Id FROM Account WHERE BillingCity = null';
		Soql soql = DatabaseLayer.newSoql(queryStr);

		Test.startTest();
		String result = soql?.toString();
		Test.stopTest();

		Assert.areEqual(queryStr, result, 'Expected exact query round-trip');
	}

	@IsTest
	private static void shouldRoundTripBooleanComparison() {
		DatabaseLayer.useMocks();
		String queryStr = 'SELECT Id FROM Opportunity WHERE IsClosed = true';
		Soql soql = DatabaseLayer.newSoql(queryStr);

		Test.startTest();
		String result = soql?.toString();
		Test.stopTest();

		Assert.areEqual(queryStr, result, 'Expected exact query round-trip');
	}

	@IsTest
	private static void shouldRoundTripGreaterOrEqualFilter() {
		DatabaseLayer.useMocks();
		String queryStr = 'SELECT Id FROM Opportunity WHERE Amount >= 10000';
		Soql soql = DatabaseLayer.newSoql(queryStr);

		Test.startTest();
		String result = soql?.toString();
		Test.stopTest();

		Assert.areEqual(queryStr, result, 'Expected exact query round-trip');
	}

	@IsTest
	private static void shouldRoundTripLessOrEqualFilter() {
		DatabaseLayer.useMocks();
		String queryStr = 'SELECT Id FROM Account WHERE NumberOfEmployees <= 100';
		Soql soql = DatabaseLayer.newSoql(queryStr);

		Test.startTest();
		String result = soql?.toString();
		Test.stopTest();

		Assert.areEqual(queryStr, result, 'Expected exact query round-trip');
	}

	@IsTest
	private static void shouldRoundTripForReference() {
		DatabaseLayer.useMocks();
		String queryStr = 'SELECT Id FROM Account FOR REFERENCE';
		Soql soql = DatabaseLayer.newSoql(queryStr);

		Test.startTest();
		String result = soql?.toString();
		Test.stopTest();

		Assert.areEqual(queryStr, result, 'Expected exact query round-trip');
	}

	@IsTest
	private static void shouldRoundTripForView() {
		DatabaseLayer.useMocks();
		String queryStr = 'SELECT Id FROM Account FOR VIEW';
		Soql soql = DatabaseLayer.newSoql(queryStr);

		Test.startTest();
		String result = soql?.toString();
		Test.stopTest();

		Assert.areEqual(queryStr, result, 'Expected exact query round-trip');
	}

	@IsTest
	private static void shouldRoundTripHavingWithAndLogic() {
		DatabaseLayer.useMocks();
		String queryStr = 'SELECT AccountId, COUNT(Id) FROM Opportunity GROUP BY AccountId HAVING COUNT(Id) > 5 AND Amount > 10000';
		Soql soql = DatabaseLayer.newSoql(queryStr);

		Test.startTest();
		String result = soql?.toString();
		Test.stopTest();

		Assert.areEqual(queryStr, result, 'Expected exact query round-trip');
	}

	@IsTest
	private static void shouldRoundTripLikeOperator() {
		DatabaseLayer.useMocks();
		String queryStr = 'SELECT Id FROM Account WHERE Name LIKE \'%Test%\'';
		Soql soql = DatabaseLayer.newSoql(queryStr);

		Test.startTest();
		String result = soql?.toString();
		Test.stopTest();

		Assert.areEqual(queryStr, result, 'Expected exact query round-trip');
	}

	@IsTest
	private static void shouldRoundTripLikeStartsWith() {
		DatabaseLayer.useMocks();
		String queryStr = 'SELECT Id FROM Account WHERE Name LIKE \'Test%\'';
		Soql soql = DatabaseLayer.newSoql(queryStr);

		Test.startTest();
		String result = soql?.toString();
		Test.stopTest();

		Assert.areEqual(queryStr, result, 'Expected STARTS_WITH round-trip');
	}

	@IsTest
	private static void shouldRoundTripLikeEndsWith() {
		DatabaseLayer.useMocks();
		String queryStr = 'SELECT Id FROM Account WHERE Name LIKE \'%Test\'';
		Soql soql = DatabaseLayer.newSoql(queryStr);

		Test.startTest();
		String result = soql?.toString();
		Test.stopTest();

		Assert.areEqual(queryStr, result, 'Expected ENDS_WITH round-trip');
	}

	@IsTest
	private static void shouldRoundTripLikeRawNoWildcards() {
		DatabaseLayer.useMocks();
		String queryStr = 'SELECT Id FROM Account WHERE Name LIKE \'Test\'';
		Soql soql = DatabaseLayer.newSoql(queryStr);

		Test.startTest();
		String result = soql?.toString();
		Test.stopTest();

		Assert.areEqual(queryStr, result, 'Expected raw LIKE (no wildcards) round-trip');
	}

	@IsTest
	private static void shouldRoundTripLikeWithInnerWildcards() {
		DatabaseLayer.useMocks();
		String queryStr = 'SELECT Id FROM Account WHERE Name LIKE \'%a_b%c%\'';
		Soql soql = DatabaseLayer.newSoql(queryStr);

		Test.startTest();
		String result = soql?.toString();
		Test.stopTest();

		Assert.areEqual(queryStr, result, 'Inner wildcards should stay wildcards');
	}

	@IsTest
	private static void shouldRoundTripLikeWithEscapedWildcards() {
		DatabaseLayer.useMocks();
		String queryStr = 'SELECT Id FROM Account WHERE Name LIKE \'50\\%%\'';
		Soql soql = DatabaseLayer.newSoql(queryStr);

		Test.startTest();
		String result = soql?.toString();
		Test.stopTest();

		Assert.areEqual(queryStr, result, 'Escaped wildcards should stay escaped once');
	}

	@IsTest
	private static void shouldRoundTripEscapedBackslash() {
		DatabaseLayer.useMocks();
		String queryStr = 'SELECT Id FROM Account WHERE Name = \'a\\\\b\'';
		Soql soql = DatabaseLayer.newSoql(queryStr);

		Test.startTest();
		String result = soql?.toString();
		Test.stopTest();

		Assert.areEqual(queryStr, result, 'Escaped backslash should stay escaped once');
	}

	@IsTest
	private static void shouldRoundTripEscapedControlCharacters() {
		DatabaseLayer.useMocks();
		String queryStr = 'SELECT Id FROM Account WHERE Name = \'x\\ny\\tz\'';
		Soql soql = DatabaseLayer.newSoql(queryStr);

		Test.startTest();
		String result = soql?.toString();
		Test.stopTest();

		Assert.areEqual(queryStr, result, 'Escaped control characters should stay escaped once');
	}

	@IsTest
	private static void shouldRoundTripEscapesInInList() {
		DatabaseLayer.useMocks();
		String queryStr = 'SELECT Id FROM Account WHERE Name IN (\'O\\\'Brien\', \'a\\\\\')';
		Soql soql = DatabaseLayer.newSoql(queryStr);

		Test.startTest();
		String result = soql?.toString();
		Test.stopTest();

		Assert.areEqual(queryStr, result, 'Escapes in list items should stay escaped once');
	}

	@IsTest
	private static void shouldRoundTripLikeEndingInEscapedBackslash() {
		DatabaseLayer.useMocks();
		String queryStr = 'SELECT Id FROM Account WHERE Name LIKE \'%path\\\\\' LIMIT 1';
		Soql soql = DatabaseLayer.newSoql(queryStr);

		Test.startTest();
		String result = soql?.toString();
		Test.stopTest();

		Assert.areEqual(queryStr, result, 'The quote after an escaped backslash should close the string');
	}

	@IsTest
	private static void shouldRoundTripEscapedBackslashBeforeAnd() {
		DatabaseLayer.useMocks();
		String queryStr = 'SELECT Id FROM Account WHERE Name = \'a\\\\\' AND Industry = \'Tech\'';
		Soql soql = DatabaseLayer.newSoql(queryStr);

		Test.startTest();
		String result = soql?.toString();
		Test.stopTest();

		Assert.areEqual(queryStr, result, 'The AND after an escaped backslash should split the conditions');
	}

	@IsTest
	private static void shouldRoundTripRawLikeThatLooksLikeDateTime() {
		DatabaseLayer.useMocks();
		String queryStr = 'SELECT Id FROM Account WHERE Name LIKE \'2025-01-01 Ticket_%\'';
		Soql soql = DatabaseLayer.newSoql(queryStr);

		Test.startTest();
		String result = soql?.toString();
		Test.stopTest();

		Assert.areEqual(queryStr, result, 'A LIKE pattern should stay quoted');
	}

	@IsTest
	private static void shouldRoundTripNotLikeOperator() {
		DatabaseLayer.useMocks();
		String queryStr = 'SELECT Id FROM Account WHERE Name NOT LIKE \'%Test%\'';
		Soql soql = DatabaseLayer.newSoql(queryStr);

		Test.startTest();
		String result = soql?.toString();
		Test.stopTest();

		Assert.areEqual(queryStr, result, 'Expected NOT LIKE round-trip');
	}

	@IsTest
	private static void shouldNarrowParsedOrWhenAddingWhere() {
		DatabaseLayer.useMocks();
		String queryStr = 'SELECT Id FROM Task WHERE Status = \'Completed\' OR Status = \'Deferred\'';
		Soql query = DatabaseLayer.newSoql(queryStr);

		Test.startTest();
		String result = query?.addWhere(Task.Priority, Soql.EQUALS, 'High')?.toString();
		Test.stopTest();

		String expected = 'SELECT Id FROM Task WHERE (Status = \'Completed\' OR Status = \'Deferred\') AND Priority = \'High\'';
		Assert.areEqual(expected, result, 'A condition added after parsing should narrow the parsed OR');
	}

	@IsTest
	private static void shouldRoundTripTextThatGrowsWhenUpperCased() {
		DatabaseLayer.useMocks();
		String queryStr = 'SELECT Id FROM Account WHERE Name = \'Straße\' LIMIT 1';
		Soql soql = DatabaseLayer.newSoql(queryStr);

		Test.startTest();
		String result = soql?.toString();
		Test.stopTest();

		Assert.areEqual(queryStr, result, 'Expected exact query round-trip');
	}

	@IsTest
	private static void shouldAddOrderByAfterParsingQueryWithoutOrderBy() {
		DatabaseLayer.useMocks();
		Soql query = DatabaseLayer.newSoql('SELECT Id FROM Account');

		Test.startTest();
		String result = query?.addOrderBy(Account.Name, Soql.SortDirection.ASCENDING)?.toString();
		Test.stopTest();

		String expected = 'SELECT Id FROM Account ORDER BY Name ASC NULLS LAST';
		Assert.areEqual(expected, result, 'Expected only the added ORDER BY item');
	}

	@IsTest
	private static void shouldRoundTripParenthesisInsideStringLiteral() {
		DatabaseLayer.useMocks();
		String queryStr = 'SELECT Id FROM Account WHERE (Name = \':)\' OR Name = \'x\')';
		Soql soql = DatabaseLayer.newSoql(queryStr);

		Test.startTest();
		String result = soql?.toString();
		Test.stopTest();

		Assert.areEqual(queryStr, result, 'A parenthesis inside a string literal should not close the group');
	}

	@IsTest
	private static void shouldParseSymbolOperatorWithoutSpaces() {
		DatabaseLayer.useMocks();
		Soql soql = DatabaseLayer.newSoql('SELECT Id FROM Account WHERE Name=\'Acme\'');

		Test.startTest();
		String result = soql?.toString();
		Test.stopTest();

		String expected = 'SELECT Id FROM Account WHERE Name = \'Acme\'';
		Assert.areEqual(expected, result, 'Expected the operator found without spaces around it');
	}

	@IsTest
	private static void shouldParseKeywordAfterNewline() {
		DatabaseLayer.useMocks();
		Soql soql = DatabaseLayer.newSoql('SELECT Id\nFROM Account');

		Test.startTest();
		String result = soql?.toString();
		Test.stopTest();

		Assert.areEqual('SELECT Id FROM Account', result, 'Expected FROM found after a newline');
	}

	@IsTest
	private static void shouldGracefullyIgnoreMalformedSubquery() {
		// A subquery without a FROM clause should be silently skipped, leaving other fields intact
		DatabaseLayer.useMocks();
		Soql soql = DatabaseLayer.newSoql('SELECT (SELECT Id, Name), Id FROM Account');

		Test.startTest();
		String result = soql?.toString();
		Test.stopTest();

		Assert.areEqual('SELECT Id FROM Account', result, 'Expected malformed subquery to be silently ignored');
	}

	@IsTest
	private static void shouldReturnStringLengthForUnclosedParen() {
		DatabaseLayer.useMocks();
		SoqlParser parser = new SoqlParser();

		Test.startTest();
		Integer result = parser.findMatchingParen('(unclosed text here', 0);
		Test.stopTest();

		Assert.areEqual(19, result, 'Expected string length when no closing paren found');
	}

	@IsTest
	private static void shouldDefaultEqualsForNoOperator() {
		DatabaseLayer.useMocks();
		SoqlParser parser = new SoqlParser();

		Test.startTest();
		Soql.Condition condition = parser.parseCondition('Name');
		Test.stopTest();

		Assert.areEqual('Name', condition.property, 'Expected field name preserved');
		Assert.areEqual('=', condition.operator.toString(), 'Expected default = operator');
		Assert.isNull(condition.value, 'Expected null value for bare field');
	}

	@IsTest
	private static void shouldParseDecimalLiteral() {
		DatabaseLayer.useMocks();
		SoqlParser parser = new SoqlParser();

		Test.startTest();
		Object result = parser.parseValue('123.45');
		Test.stopTest();

		Assert.areEqual(123.45, (Decimal) result, 'Expected Decimal 123.45');
	}

	@IsTest
	private static void shouldPassThroughSoqlDateLiteral() {
		// SOQL date functions (TODAY, LAST_WEEK, etc.) are not parseable as Date/DateTime
		DatabaseLayer.useMocks();

		Test.startTest();
		String result = SoqlParserTest.renderValue('TODAY');
		Test.stopTest();

		Assert.areEqual('TODAY', result, 'Expected unrecognized token rendered as written');
	}

	@IsTest
	private static void shouldPreserveSubqueryInListValue() {
		DatabaseLayer.useMocks();

		Test.startTest();
		String result = SoqlParserTest.renderValue('(SELECT Id FROM Account)');
		Test.stopTest();

		Assert.areEqual('(SELECT Id FROM Account)', result, 'Expected subquery rendered as written');
	}

	@IsTest
	private static void shouldKeepOutOfRangeDateAsWritten() {
		// Feb 30 is not a real date; parser should keep it as written rather than throw
		DatabaseLayer.useMocks();

		Test.startTest();
		String result = SoqlParserTest.renderValue('2025-02-30');
		Test.stopTest();

		Assert.areEqual('2025-02-30', result, 'Expected unparseable date rendered as written');
	}

	@IsTest
	private static void shouldKeepInvalidDateFormatAsWritten() {
		DatabaseLayer.useMocks();

		Test.startTest();
		String result = SoqlParserTest.renderValue('20200615XX');
		Test.stopTest();

		Assert.areEqual('20200615XX', result, 'Expected non-date token rendered as written');
	}

	@IsTest
	private static void shouldKeepNonNumericDateAsWritten() {
		DatabaseLayer.useMocks();

		Test.startTest();
		String result = SoqlParserTest.renderValue('XXXX-06-15');
		Test.stopTest();

		Assert.areEqual('XXXX-06-15', result, 'Expected non-numeric year rendered as written');
	}

	@IsTest
	private static void shouldFallbackForUnrecognizedOperator() {
		// Unrecognized operators are not matched; the full string becomes the field name with EQUALS null
		DatabaseLayer.useMocks();
		SoqlParser parser = new SoqlParser();

		Test.startTest();
		Soql.Condition condition = parser.parseCondition('Name INVALIDOP value');
		Test.stopTest();

		Assert.areEqual('Name INVALIDOP value', condition.property, 'Expected full string preserved as field');
		Assert.areEqual('=', condition.operator.toString(), 'Expected default = operator');
		Assert.isNull(condition.value, 'Expected null value');
	}

	@IsTest
	private static void shouldRoundTripUnicodeStringLiteral() {
		DatabaseLayer.useMocks();
		String queryStr = 'SELECT Id FROM Account WHERE Name = \'Ünïcödé\'';
		Soql soql = DatabaseLayer.newSoql(queryStr);

		Test.startTest();
		String result = soql?.toString();
		Test.stopTest();

		Assert.areEqual(queryStr, result, 'Expected unicode string literal to round-trip');
	}

	@IsTest
	private static void shouldKeepStringLiteralAsWritten() {
		DatabaseLayer.useMocks();

		Test.startTest();
		String result = SoqlParserTest.renderValue('\'O\\\'Brien\'');
		Test.stopTest();

		Assert.areEqual('\'O\\\'Brien\'', result, 'Expected string literal rendered as written');
	}

	@IsTest
	private static void shouldHandleDeeplyNestedParentheses() {
		// Triple-wrapped single condition — recursion should resolve without error and simplify
		DatabaseLayer.useMocks();
		String queryStr = 'SELECT Id FROM Account WHERE (((Name = \'test\')))';
		Soql soql = DatabaseLayer.newSoql(queryStr);

		Test.startTest();
		String result = soql?.toString();
		Test.stopTest();

		Assert.areEqual(
			'SELECT Id FROM Account WHERE Name = \'test\'',
			result,
			'Expected redundant parens to simplify'
		);
	}

	@IsTest
	private static void shouldRoundTripRelativeDateLiterals() {
		DatabaseLayer.useMocks();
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

		Test.startTest();
		for (String literal : literals) {
			String queryStr = 'SELECT Id FROM Opportunity WHERE CloseDate = ' + literal;
			String result = DatabaseLayer.newSoql(queryStr)?.toString();
			Assert.areEqual(queryStr, result, 'Date literal was not preserved: ' + literal);
		}
		Test.stopTest();
	}

	@IsTest
	private static void shouldRoundTripValuesAsWritten() {
		DatabaseLayer.useMocks();
		DatabaseLayerTestUtils.passLiteralsThrough();
		List<String> queries = SoqlParserTest.initVerbatimQueries();

		Test.startTest();
		List<String> results = SoqlParserTest.roundTrip(queries);
		Test.stopTest();

		Assert.areEqual(queries, results, 'Value was not rendered as written');
	}

	@IsTest
	private static void shouldRoundTripValuesAsWrittenWhenQuotingAllStrings() {
		DatabaseLayer.useMocks();
		DatabaseLayerTestUtils.quoteAllStrings();
		List<String> queries = SoqlParserTest.initVerbatimQueries();

		Test.startTest();
		List<String> results = SoqlParserTest.roundTrip(queries);
		Test.stopTest();

		Assert.areEqual(queries, results, 'Value was not rendered as written');
	}

	@SuppressWarnings('PMD.EmptyCatchBlock')
	@IsTest
	private static void shouldThrowQueryExceptionOnParseFailure() {
		DatabaseLayer.useMocks();
		SoqlParser parser = new SoqlParser();
		Soql soql = DatabaseLayer.newSoql('SELECT Id FROM Account');

		Test.startTest();
		try {
			parser.parse(soql, null);
			Assert.fail('Expected a System.QueryException');
		} catch (System.QueryException error) {
			// As expected...
		}
		Test.stopTest();
	}

	// **** HELPER **** //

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
		SoqlParser parser = new SoqlParser();
		Object value = parser.parseValue(token);
		return String.valueOf(value);
	}

	/**
	 * @description Parses each query string, then renders it back
	 * @param queries The query strings
	 * @return The rendered queries, in order
	 */
	private static List<String> roundTrip(List<String> queries) {
		List<String> results = new List<String>{};
		for (String queryStr : queries) {
			String result = DatabaseLayer.newSoql(queryStr)?.toString();
			results?.add(result);
		}
		return results;
	}
}
