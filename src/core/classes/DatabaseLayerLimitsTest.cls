@IsTest
private class DatabaseLayerLimitsTest {
	// **** TESTS **** //
	@IsTest
	private static void shouldCheckEachLimitAgainstThePlatform() {
		List<DatabaseLayerLimits.GovernorLimit> governorLimits = DatabaseLayerLimitsTest.getAllLimits();
		Exception caught;

		Test.startTest();
		try {
			for (DatabaseLayerLimits.GovernorLimit governorLimit : governorLimits) {
				governorLimit?.check(0);
			}
		} catch (Exception error) {
			caught = error;
		}
		Test.stopTest();

		Assert.isNull(caught, 'Blocked an operation that spends nothing');
	}

	@IsTest
	private static void shouldAllowTheLastQuery() {
		MockDatabase.Limits.setUsage(DatabaseLayerLimits.QUERIES, Limits.getLimitQueries() - 1);
		Exception caught;

		Test.startTest();
		try {
			DatabaseLayerLimits.QUERIES?.check(1);
		} catch (Exception error) {
			caught = error;
		}
		Test.stopTest();

		Assert.isNull(caught, 'Blocked the last query');
	}

	@IsTest
	private static void shouldAllowTheLastDmlRows() {
		MockDatabase.Limits.setUsage(DatabaseLayerLimits.DML_ROWS, Limits.getLimitDmlRows() - 2);
		Exception caught;

		Test.startTest();
		try {
			DatabaseLayerLimits.DML_ROWS?.check(2);
		} catch (Exception error) {
			caught = error;
		}
		Test.stopTest();

		Assert.isNull(caught, 'Blocked the last DML rows');
	}

	@IsTest
	private static void shouldBlockAStatementPastTheDmlStatementLimit() {
		Integer usage = Limits.getLimitDmlStatements();
		MockDatabase.Limits.setUsage(DatabaseLayerLimits.DML_STATEMENTS, usage);
		String expected = 'Too many DML statements: ' + (usage + 1);

		Test.startTest();
		Exception caught = DatabaseLayerLimitsTest.check(DatabaseLayerLimits.DML_STATEMENTS, 1);
		Test.stopTest();

		Assert.areEqual(expected, caught?.getMessage(), 'Wrong message');
	}

	@IsTest
	private static void shouldBlockAFetchPastTheFetchCallLimit() {
		Integer usage = Limits.getLimitFetchCallsOnApexCursor();
		MockDatabase.Limits.setUsage(DatabaseLayerLimits.FETCH_CALLS_ON_APEX_CURSOR, usage);
		String expected = 'Too many fetch calls on Apex cursors: ' + (usage + 1);

		Test.startTest();
		Exception caught = DatabaseLayerLimitsTest.check(DatabaseLayerLimits.FETCH_CALLS_ON_APEX_CURSOR, 1);
		Test.stopTest();

		Assert.areEqual(expected, caught?.getMessage(), 'Wrong message');
	}

	@IsTest
	private static void shouldBlockSubqueriesPastTheAggregateQueryLimit() {
		Integer usage = Limits.getLimitAggregateQueries() - 1;
		MockDatabase.Limits.setUsage(DatabaseLayerLimits.AGGREGATE_QUERIES, usage);
		String expected = 'Too many aggregate queries: ' + (usage + 2);

		Test.startTest();
		Exception caught = DatabaseLayerLimitsTest.check(DatabaseLayerLimits.AGGREGATE_QUERIES, 2);
		Test.stopTest();

		Assert.areEqual(expected, caught?.getMessage(), 'Wrong message');
	}

	@IsTest
	private static void shouldBlockRowsPastTheQueryRowLimit() {
		Integer usage = Limits.getLimitQueryRows() - 1;
		MockDatabase.Limits.setUsage(DatabaseLayerLimits.QUERY_ROWS, usage);
		String expected = 'Too many query rows: ' + (usage + 2);

		Test.startTest();
		Exception caught = DatabaseLayerLimitsTest.check(DatabaseLayerLimits.QUERY_ROWS, 2);
		Test.stopTest();

		Assert.areEqual(expected, caught?.getMessage(), 'Wrong message');
	}

	@IsTest
	private static void shouldBlockQueriesPastTheQueryLimit() {
		Integer usage = Limits.getLimitQueries() - 2;
		MockDatabase.Limits.setUsage(DatabaseLayerLimits.QUERIES, usage);
		String expected = 'Too many SOQL queries: ' + (usage + 3);

		Test.startTest();
		Exception caught = DatabaseLayerLimitsTest.check(DatabaseLayerLimits.QUERIES, 3);
		Test.stopTest();

		Assert.areEqual(expected, caught?.getMessage(), 'Wrong message');
	}

	@IsTest
	private static void shouldAllowTheLastEmailInvocation() {
		Integer usage = Limits.getLimitEmailInvocations() - 1;
		MockDatabase.Limits.setUsage(DatabaseLayerLimits.EMAIL_INVOCATIONS, usage);
		Exception caught;

		Test.startTest();
		try {
			DatabaseLayerLimits.EMAIL_INVOCATIONS?.check(1);
		} catch (Exception error) {
			caught = error;
		}
		Test.stopTest();

		Assert.isNull(caught, 'Blocked the last email invocation');
	}

	@IsTest
	private static void shouldBlockAnEmailInvocationPastTheLimit() {
		Integer usage = Limits.getLimitEmailInvocations();
		MockDatabase.Limits.setUsage(DatabaseLayerLimits.EMAIL_INVOCATIONS, usage);
		String expected = 'Too many Email Invocations: ' + (usage + 1);

		Test.startTest();
		Exception caught = DatabaseLayerLimitsTest.check(DatabaseLayerLimits.EMAIL_INVOCATIONS, 1);
		Test.stopTest();

		Assert.areEqual(expected, caught?.getMessage(), 'Wrong message');
	}

	// **** HELPER **** //
	/**
	 * @description Checks a limit, expecting the check to throw
	 * @param governorLimit The limit to check
	 * @param amount How much of the limit to spend
	 * @return The DatabaseLayer.LimitException the check threw
	 */
	private static Exception check(DatabaseLayerLimits.GovernorLimit governorLimit, Integer amount) {
		Exception caught;
		try {
			governorLimit?.check(amount);
			Assert.fail('Did not throw a DatabaseLayer.LimitException');
		} catch (DatabaseLayer.LimitException error) {
			caught = error;
		}
		return caught;
	}

	/**
	 * @description Every limit DatabaseLayerLimits checks
	 * @return The limits
	 */
	private static List<DatabaseLayerLimits.GovernorLimit> getAllLimits() {
		return new List<DatabaseLayerLimits.GovernorLimit>{
			DatabaseLayerLimits.AGGREGATE_QUERIES,
			DatabaseLayerLimits.DML_ROWS,
			DatabaseLayerLimits.DML_STATEMENTS,
			DatabaseLayerLimits.EMAIL_INVOCATIONS,
			DatabaseLayerLimits.FETCH_CALLS_ON_APEX_CURSOR,
			DatabaseLayerLimits.QUERIES,
			DatabaseLayerLimits.QUERY_ROWS
		};
	}
}
