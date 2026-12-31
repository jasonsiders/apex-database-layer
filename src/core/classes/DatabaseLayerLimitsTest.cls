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
	private static void shouldReadThePlatformUsage() {
		List<Account> accounts = new List<Account>{ new Account(Name = 'First'), new Account(Name = 'Second') };
		DatabaseLayerLimits governorLimits = DatabaseLayer.Limits;

		Test.startTest();
		DatabaseLayer.Soql.newQuery(Account.SObjectType)?.query();
		DatabaseLayer.Dml.doInsert(accounts);
		Integer queries = governorLimits.QUERIES?.getUsage();
		Integer statements = governorLimits.DML_STATEMENTS?.getUsage();
		Integer rows = governorLimits.DML_ROWS?.getUsage();
		Test.stopTest();

		Assert.areEqual(1, queries, 'Wrong SOQL queries');
		Assert.areEqual(1, statements, 'Wrong DML statements');
		Assert.areEqual(2, rows, 'Wrong DML rows');
	}

	@IsTest
	private static void shouldAllowTheLastQuery() {
		MockDatabase.Limits.setUsage(DatabaseLayer.Limits.QUERIES, Limits.getLimitQueries() - 1);

		Test.startTest();
		Exception caught = DatabaseLayerLimitsTest.check(DatabaseLayer.Limits.QUERIES, 1);
		Test.stopTest();

		Assert.isNull(caught, 'Blocked the last query');
	}

	@IsTest
	private static void shouldAllowTheLastDmlRows() {
		MockDatabase.Limits.setUsage(DatabaseLayer.Limits.DML_ROWS, Limits.getLimitDmlRows() - 2);

		Test.startTest();
		Exception caught = DatabaseLayerLimitsTest.check(DatabaseLayer.Limits.DML_ROWS, 2);
		Test.stopTest();

		Assert.isNull(caught, 'Blocked the last DML rows');
	}

	@IsTest
	private static void shouldBlockAStatementPastTheDmlStatementLimit() {
		Integer usage = Limits.getLimitDmlStatements();
		MockDatabase.Limits.setUsage(DatabaseLayer.Limits.DML_STATEMENTS, usage);
		String expected = 'Too many DML statements: ' + (usage + 1);

		Test.startTest();
		Exception caught = DatabaseLayerLimitsTest.check(DatabaseLayer.Limits.DML_STATEMENTS, 1);
		Test.stopTest();

		Assert.areEqual(expected, caught?.getMessage(), 'Wrong message');
	}

	@IsTest
	private static void shouldBlockAFetchPastTheFetchCallLimit() {
		Integer usage = Limits.getLimitFetchCallsOnApexCursor();
		MockDatabase.Limits.setUsage(DatabaseLayer.Limits.FETCH_CALLS_ON_APEX_CURSOR, usage);
		String expected = 'Too many fetch calls on Apex cursors: ' + (usage + 1);

		Test.startTest();
		Exception caught = DatabaseLayerLimitsTest.check(DatabaseLayer.Limits.FETCH_CALLS_ON_APEX_CURSOR, 1);
		Test.stopTest();

		Assert.areEqual(expected, caught?.getMessage(), 'Wrong message');
	}

	@IsTest
	private static void shouldBlockSubqueriesPastTheAggregateQueryLimit() {
		Integer usage = Limits.getLimitAggregateQueries() - 1;
		MockDatabase.Limits.setUsage(DatabaseLayer.Limits.AGGREGATE_QUERIES, usage);
		String expected = 'Too many aggregate queries: ' + (usage + 2);

		Test.startTest();
		Exception caught = DatabaseLayerLimitsTest.check(DatabaseLayer.Limits.AGGREGATE_QUERIES, 2);
		Test.stopTest();

		Assert.areEqual(expected, caught?.getMessage(), 'Wrong message');
	}

	@IsTest
	private static void shouldBlockRowsPastTheQueryRowLimit() {
		Integer usage = Limits.getLimitQueryRows() - 1;
		MockDatabase.Limits.setUsage(DatabaseLayer.Limits.QUERY_ROWS, usage);
		String expected = 'Too many query rows: ' + (usage + 2);

		Test.startTest();
		Exception caught = DatabaseLayerLimitsTest.check(DatabaseLayer.Limits.QUERY_ROWS, 2);
		Test.stopTest();

		Assert.areEqual(expected, caught?.getMessage(), 'Wrong message');
	}

	@IsTest
	private static void shouldBlockQueriesPastTheQueryLimit() {
		Integer usage = Limits.getLimitQueries() - 2;
		MockDatabase.Limits.setUsage(DatabaseLayer.Limits.QUERIES, usage);
		String expected = 'Too many SOQL queries: ' + (usage + 3);

		Test.startTest();
		Exception caught = DatabaseLayerLimitsTest.check(DatabaseLayer.Limits.QUERIES, 3);
		Test.stopTest();

		Assert.areEqual(expected, caught?.getMessage(), 'Wrong message');
	}

	@IsTest
	private static void shouldAllowTheLastEmailInvocation() {
		Integer usage = Limits.getLimitEmailInvocations() - 1;
		MockDatabase.Limits.setUsage(DatabaseLayer.Limits.EMAIL_INVOCATIONS, usage);

		Test.startTest();
		Exception caught = DatabaseLayerLimitsTest.check(DatabaseLayer.Limits.EMAIL_INVOCATIONS, 1);
		Test.stopTest();

		Assert.isNull(caught, 'Blocked the last email invocation');
	}

	@IsTest
	private static void shouldBlockAnEmailInvocationPastTheLimit() {
		Integer usage = Limits.getLimitEmailInvocations();
		MockDatabase.Limits.setUsage(DatabaseLayer.Limits.EMAIL_INVOCATIONS, usage);
		String expected = 'Too many Email Invocations: ' + (usage + 1);

		Test.startTest();
		Exception caught = DatabaseLayerLimitsTest.check(DatabaseLayer.Limits.EMAIL_INVOCATIONS, 1);
		Test.stopTest();

		Assert.areEqual(expected, caught?.getMessage(), 'Wrong message');
	}

	// **** HELPER **** //
	/**
	 * @description Checks a limit
	 * @param governorLimit The limit to check
	 * @param amount How much of the limit to spend
	 * @return The DatabaseLayer.LimitException the check threw, or null if it passed
	 */
	private static Exception check(DatabaseLayerLimits.GovernorLimit governorLimit, Integer amount) {
		Exception caught;
		try {
			governorLimit?.check(amount);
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
			DatabaseLayer.Limits.AGGREGATE_QUERIES,
			DatabaseLayer.Limits.DML_ROWS,
			DatabaseLayer.Limits.DML_STATEMENTS,
			DatabaseLayer.Limits.EMAIL_INVOCATIONS,
			DatabaseLayer.Limits.FETCH_CALLS_ON_APEX_CURSOR,
			DatabaseLayer.Limits.QUERIES,
			DatabaseLayer.Limits.QUERY_ROWS
		};
	}
}
