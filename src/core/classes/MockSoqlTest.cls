@IsTest
private class MockSoqlTest {
	private static final Integer NUM_ACCOUNTS;

	static {
		DatabaseLayer.useMocks();
		NUM_ACCOUNTS = 10;
	}

	// **** TESTS **** //
	@IsTest
	private static void shouldMockCountQuery() {
		Soql.Aggregation count = new Soql.Aggregation(Soql.Function.COUNT);
		MockSoql soql = (MockSoql) DatabaseLayer.Soql?.newQuery(Account.SObjectType)?.addSelect(count);
		List<Account> accounts = MockSoqlTest.initAccounts(NUM_ACCOUNTS);
		soql?.setMock()?.withResults(accounts);

		Test.startTest();
		Integer results = soql?.countQuery();
		Integer queryCount = Limits.getQueries();
		Test.stopTest();

		Assert.areEqual(0, queryCount, 'Actually executed SOQL');
		Assert.areEqual(NUM_ACCOUNTS, results, 'Wrong # of Accounts returned');
	}

	@IsTest
	private static void shouldMockCountQueryErrors() {
		MockSoql soql = (MockSoql) DatabaseLayer.Soql?.newQuery(Account.SObjectType)?.addSelect(Account.Name);
		soql?.setMock()?.withError();
		System.QueryException caught;

		Test.startTest();
		try {
			soql?.countQuery();
			Assert.fail('The injected exception was not thrown');
		} catch (System.QueryException error) {
			caught = error;
		}
		Integer queryCount = Limits.getQueries();
		Test.stopTest();

		Assert.areEqual(0, queryCount, 'Actually executed SOQL');
		Boolean hasQuery = caught?.getMessage()?.contains('Query: [SELECT COUNT() FROM Account]');
		Assert.areEqual(true, hasQuery, 'Did not append query to error');
	}

	@IsTest
	private static void shouldOpenAMockCursorPastTheQueryLimit() {
		MockSoql soql = (MockSoql) DatabaseLayer.Soql?.newQuery(Account.SObjectType);
		List<Account> accounts = MockSoqlTest.initAccounts(NUM_ACCOUNTS);
		soql?.setMock()?.withResults(accounts);
		MockDatabase.Limits.setUsage(DatabaseLayer.GovernorLimit.QUERIES, Limits.getLimitQueries());

		Test.startTest();
		Soql.Cursor cursor = soql?.getCursor();
		Test.stopTest();

		Assert.areEqual(NUM_ACCOUNTS, cursor?.getNumRecords(), 'Wrong # of records stored in cursor');
	}

	@IsTest
	private static void shouldBlockAMockFetchPastTheFetchLimit() {
		MockSoql soql = (MockSoql) DatabaseLayer.Soql?.newQuery(Account.SObjectType);
		List<Account> accounts = MockSoqlTest.initAccounts(NUM_ACCOUNTS);
		soql?.setMock()?.withResults(accounts);
		Soql.Cursor cursor = soql?.getCursor();
		Integer usage = Limits.getLimitFetchCallsOnApexCursor();
		MockDatabase.Limits.setUsage(DatabaseLayer.GovernorLimit.FETCH_CALLS_ON_APEX_CURSOR, usage);

		Test.startTest();
		DatabaseLayer.LimitException caught;
		try {
			cursor?.fetch(0, 1);
			Assert.fail('Did not throw a DatabaseLayer.LimitException');
		} catch (DatabaseLayer.LimitException error) {
			caught = error;
		}
		Test.stopTest();

		String expected = 'Too many fetch calls on Apex cursors: ' + (usage + 1);
		Assert.areEqual(expected, caught?.getMessage(), 'Wrong error');
	}

	@IsTest
	private static void shouldAddEachMockFetchToTheSimulatedUsage() {
		MockSoql soql = (MockSoql) DatabaseLayer.Soql?.newQuery(Account.SObjectType);
		List<Account> accounts = MockSoqlTest.initAccounts(NUM_ACCOUNTS);
		soql?.setMock()?.withResults(accounts);
		Soql.Cursor cursor = soql?.getCursor();
		MockDatabase.Limits.simulate();

		Test.startTest();
		cursor?.fetch(0, 2);
		Test.stopTest();

		Integer queries = MockDatabase.Limits.getUsage(DatabaseLayer.GovernorLimit.QUERIES);
		Integer fetchCalls = MockDatabase.Limits.getUsage(DatabaseLayer.GovernorLimit.FETCH_CALLS_ON_APEX_CURSOR);
		Integer rows = MockDatabase.Limits.getUsage(DatabaseLayer.GovernorLimit.QUERY_ROWS);
		Assert.areEqual(1, queries, 'Wrong queries');
		Assert.areEqual(1, fetchCalls, 'Wrong fetch calls');
		Assert.areEqual(2, rows, 'Wrong rows');
	}

	@IsTest
	private static void shouldNotSpendTheLimitsOfAnInvalidMockFetch() {
		MockSoql soql = (MockSoql) DatabaseLayer.Soql?.newQuery(Account.SObjectType);
		List<Account> accounts = MockSoqlTest.initAccounts(NUM_ACCOUNTS);
		soql?.setMock()?.withResults(accounts);
		Soql.Cursor cursor = soql?.getCursor();
		MockDatabase.Limits.simulate();

		Test.startTest();
		try {
			cursor?.fetch(0, -1);
			Assert.fail('Did not throw a Soql.InvalidParameterValueException');
		} catch (Soql.InvalidParameterValueException expected) {
			// As expected...
		}
		Test.stopTest();

		Integer rows = MockDatabase.Limits.getUsage(DatabaseLayer.GovernorLimit.QUERY_ROWS);
		Integer fetchCalls = MockDatabase.Limits.getUsage(DatabaseLayer.GovernorLimit.FETCH_CALLS_ON_APEX_CURSOR);
		Assert.areEqual(0, rows, 'Spent rows on an invalid fetch');
		Assert.areEqual(0, fetchCalls, 'Spent a fetch call on an invalid fetch');
	}

	@IsTest
	private static void shouldMockCursor() {
		MockSoql soql = (MockSoql) DatabaseLayer.Soql?.newQuery(Account.SObjectType)?.addSelect(Account.Name);
		List<Account> accounts = MockSoqlTest.initAccounts(NUM_ACCOUNTS);
		soql?.setMock()?.withResults(accounts);

		Test.startTest();
		Soql.Cursor cursor = soql?.getCursor();
		Integer queryCount = Limits.getQueries();
		Test.stopTest();

		Assert.areEqual(0, queryCount, 'Actually executed SOQL');
		Assert.areNotEqual(null, cursor?.getCursor(), 'Underlying cursor is null');
		Assert.areEqual(NUM_ACCOUNTS, cursor?.getNumRecords(), 'Wrong # of records stored in cursor');
	}

	@IsTest
	private static void shouldFetchFromMockCursor() {
		MockSoql soql = (MockSoql) DatabaseLayer.Soql?.newQuery(Account.SObjectType)?.addSelect(Account.Name);
		List<Account> accounts = MockSoqlTest.initAccounts(NUM_ACCOUNTS);
		soql?.setMock()?.withResults(accounts);
		Soql.Cursor cursor = soql?.getCursor();
		Integer numToFetch = 3;

		Test.startTest();
		List<SObject> records = cursor?.fetch(0, numToFetch);
		Integer queryCount = Limits.getQueries();
		Test.stopTest();

		Assert.areEqual(0, queryCount, 'Actually executed SOQL');
		Assert.areEqual(numToFetch, records?.size(), 'Wrong # of records returned by the cursor');
	}

	@IsTest
	private static void shouldFetchAllRecordsFromCursor() {
		MockSoql soql = (MockSoql) DatabaseLayer.Soql?.newQuery(Account.SObjectType)?.addSelect(Account.Name);
		List<Account> accounts = MockSoqlTest.initAccounts(NUM_ACCOUNTS);
		soql?.setMock()?.withResults(accounts);
		Soql.Cursor cursor = soql?.getCursor();

		Test.startTest();
		List<SObject> records = cursor?.fetch(0, NUM_ACCOUNTS);
		Test.stopTest();

		Assert.areEqual(NUM_ACCOUNTS, records?.size(), 'Should fetch all records from cursor');
	}

	@IsTest
	private static void shouldFetchFromAPositionInTheRecordsListType() {
		MockSoql soql = (MockSoql) DatabaseLayer.Soql?.newQuery(Account.SObjectType);
		List<Account> accounts = new List<Account>{};
		for (Integer index = 0; index < NUM_ACCOUNTS; index++) {
			Account account = (Account) new MockRecord(Account.SObjectType)?.withId()?.toSObject();
			accounts?.add(account);
		}
		soql?.setMock()?.withResults(accounts);
		Soql.Cursor cursor = soql?.getCursor();

		Test.startTest();
		// The cast throws if the cursor returns a List<SObject> instead of the records' List<Account>
		List<Account> fetched = (List<Account>) cursor?.fetch(3, 4);
		Test.stopTest();

		List<Account> expected = new List<Account>{
			accounts?.get(3),
			accounts?.get(4),
			accounts?.get(5),
			accounts?.get(6)
		};
		Assert.areEqual(expected, fetched, 'Wrong records fetched');
	}

	@IsTest
	private static void shouldHandleCursorFetchCallWithNegativePositionParameter() {
		MockSoql soql = (MockSoql) DatabaseLayer.Soql?.newQuery(Account.SObjectType)?.addSelect(Account.Name);
		List<Account> accounts = MockSoqlTest.initAccounts(NUM_ACCOUNTS);
		soql?.setMock()?.withResults(accounts);
		Soql.Cursor cursor = soql?.getCursor();

		Test.startTest();
		try {
			cursor?.fetch(-1, 1);
			Assert.fail('Did not throw a Soql.InvalidParameterValueException for invalid position param');
		} catch (Soql.InvalidParameterValueException expected) {
			// As expected...
		}
		Test.stopTest();
	}

	@IsTest
	private static void shouldHandleCursorFetchCallWithNegativeCountParameter() {
		MockSoql soql = (MockSoql) DatabaseLayer.Soql?.newQuery(Account.SObjectType)?.addSelect(Account.Name);
		List<Account> accounts = MockSoqlTest.initAccounts(NUM_ACCOUNTS);
		soql?.setMock()?.withResults(accounts);
		Soql.Cursor cursor = soql?.getCursor();

		Test.startTest();
		try {
			cursor?.fetch(0, -1);
			Assert.fail('Did not throw a Soql.InvalidParameterValueException for invalid count param');
		} catch (Soql.InvalidParameterValueException expected) {
			// As expected...
		}
		Test.stopTest();
	}

	@IsTest
	private static void shouldHandleCursorFetchCallThatExceedsNumberOfRecords() {
		MockSoql soql = (MockSoql) DatabaseLayer.Soql?.newQuery(Account.SObjectType)?.addSelect(Account.Name);
		List<Account> accounts = MockSoqlTest.initAccounts(NUM_ACCOUNTS);
		soql?.setMock()?.withResults(accounts);
		Soql.Cursor cursor = soql?.getCursor();

		Test.startTest();
		try {
			cursor?.fetch(0, (NUM_ACCOUNTS + 1));
			Assert.fail('Did not throw a Soql.InvalidParameterValueException for fetch that exceeds upper bound');
		} catch (Soql.InvalidParameterValueException expected) {
			// As expected...
		}
		Test.stopTest();
	}

	@IsTest
	private static void shouldHandleCursorFetchCallWithNullParameters() {
		MockSoql soql = (MockSoql) DatabaseLayer.Soql?.newQuery(Account.SObjectType)?.addSelect(Account.Name);
		List<Account> accounts = MockSoqlTest.initAccounts(NUM_ACCOUNTS);
		soql?.setMock()?.withResults(accounts);
		Soql.Cursor cursor = soql?.getCursor();

		Test.startTest();
		try {
			cursor?.fetch(0, null);
			Assert.fail('Did not throw a System.NullPointerException for null fetch param');
		} catch (System.NullPointerException expected) {
			// As expected...
		}
		Test.stopTest();
	}

	@IsTest
	private static void shouldMockQueryLocator() {
		MockSoql soql = (MockSoql) DatabaseLayer.Soql?.newQuery(Account.SObjectType)?.addSelect(Account.Name);
		List<Account> accounts = MockSoqlTest.initAccounts(NUM_ACCOUNTS);
		soql?.setMock()?.withResults(accounts);

		Test.startTest();
		Soql.QueryLocator locator = soql?.getQueryLocator();
		Integer queryCount = Limits.getQueries();
		Test.stopTest();

		Assert.areEqual(0, queryCount, 'Actually executed SOQL');
		Assert.areEqual(soql?.toString(), locator?.getQuery(), 'Wrong query returned');
		System.Iterator<SObject> iterator = locator?.iterator();
		for (Integer position = 0; position < NUM_ACCOUNTS; position++) {
			MockSoqlTest.assertNextRecord(iterator, position);
		}
		Assert.areEqual(false, iterator?.hasNext(), 'Iterator should not hasNext() after the last record');
	}

	@IsTest
	private static void shouldThrowIfQueryLocatorIteratorHasNoMoreRecords() {
		MockSoql soql = (MockSoql) DatabaseLayer.Soql?.newQuery(Account.SObjectType)?.addSelect(Account.Name);
		System.Iterator<SObject> iterator = soql?.getQueryLocator()?.iterator();

		Test.startTest();
		try {
			iterator?.next();
			Assert.fail('Iterator did not throw a ' + System.NoSuchElementException.class);
		} catch (System.NoSuchElementException expected) {
			// As expected...
		}
		Test.stopTest();
	}

	@IsTest
	private static void shouldMockQueryLocatorErrors() {
		MockSoql soql = (MockSoql) DatabaseLayer.Soql?.newQuery(Account.SObjectType)?.addSelect(Account.Name);
		soql?.setMock()?.withError();
		System.QueryException caught;

		Test.startTest();
		try {
			soql?.getQueryLocator();
			Assert.fail('The injected exception was not thrown');
		} catch (System.QueryException error) {
			caught = error;
		}
		Integer queryCount = Limits.getQueries();
		Test.stopTest();

		Assert.areEqual(0, queryCount, 'Actually executed SOQL');
		Boolean hasQuery = caught?.getMessage()?.contains(soql?.toString());
		Assert.areEqual(true, hasQuery, 'Did not append query to error');
	}

	@IsTest
	private static void shouldMockQuery() {
		MockSoql soql = (MockSoql) DatabaseLayer.Soql?.newQuery(Account.SObjectType)?.addSelect(Account.Name);
		List<Account> accounts = MockSoqlTest.initAccounts(NUM_ACCOUNTS);
		soql?.setMock()?.withResults(accounts);

		Test.startTest();
		List<Account> results = soql?.query();
		Integer queryCount = Limits.getQueries();
		Test.stopTest();

		Assert.areEqual(0, queryCount, 'Actually executed SOQL');
		Assert.areEqual(accounts, results, 'Did not return the injected accounts');
	}

	@IsTest
	private static void shouldMockQueryErrors() {
		MockSoql soql = (MockSoql) DatabaseLayer.Soql?.newQuery(Account.SObjectType)?.addSelect(Account.Name);
		soql?.setMock()?.withError();
		System.QueryException caught;

		Test.startTest();
		try {
			soql?.query();
			Assert.fail('The injected exception was not thrown');
		} catch (System.QueryException error) {
			caught = error;
		}
		Integer queryCount = Limits.getQueries();
		Test.stopTest();

		Assert.areEqual(0, queryCount, 'Actually executed SOQL');
		Boolean hasQuery = caught?.getMessage()?.contains(soql?.toString());
		Assert.areEqual(true, hasQuery, 'Did not append query to error');
	}

	@IsTest
	private static void shouldMockAggregateQuery() {
		MockSoql soql = MockSoqlTest.initUserCountByProfileQuery();
		MockSoql.AggregateResult mockResult1 = new MockSoql.AggregateResult()
			?.addParameter('Foo Profile')
			?.addParameter(123);
		MockSoql.AggregateResult mockResult2 = new MockSoql.AggregateResult()
			?.addParameter('Bar Profile')
			?.addParameter(45);
		List<Soql.AggregateResult> mockResults = new List<Soql.AggregateResult>{ mockResult1, mockResult2 };
		soql?.setMock()?.withResults(mockResults);

		Test.startTest();
		List<Soql.AggregateResult> results = soql?.aggregateQuery();
		Integer queryCount = Limits.getQueries();
		Test.stopTest();

		Assert.areEqual(0, queryCount, 'Actually executed SOQL');
		Integer numResults = results?.size();
		Assert.areEqual(mockResults?.size(), numResults, 'Wrong # of AggregateResults');
		for (Integer index = 0; index < numResults; index++) {
			MockSoqlTest.assertSameAggregateValues(mockResults?.get(index), results?.get(index));
		}
	}

	@IsTest
	private static void shouldMockAggregateQueryErrors() {
		MockSoql soql = MockSoqlTest.initUserCountByProfileQuery();
		soql?.setMock()?.withError();
		System.QueryException caught;

		Test.startTest();
		try {
			soql?.aggregateQuery();
			Assert.fail('The injected exception was not thrown');
		} catch (System.QueryException error) {
			caught = error;
		}
		Integer queryCount = Limits.getQueries();
		Test.stopTest();

		Assert.areEqual(0, queryCount, 'Actually executed SOQL');
		Boolean hasQuery = caught?.getMessage()?.contains(soql?.toString());
		Assert.areEqual(true, hasQuery, 'Did not append query to error');
	}

	@IsTest
	private static void shouldMockQueryAndCastToType() {
		MockSoql soql = MockSoqlTest.initUserCountByProfileQuery();
		MockSoqlTest.SampleWrapper mockResult1 = new MockSoqlTest.SampleWrapper()?.wrap('Foo Profile', 123);
		MockSoqlTest.SampleWrapper mockResult2 = new MockSoqlTest.SampleWrapper()?.wrap('Bar Profile', 45);
		List<MockSoqlTest.SampleWrapper> mockResults = new List<MockSoqlTest.SampleWrapper>{ mockResult1, mockResult2 };
		soql?.setMock()?.withResults(mockResults);

		Test.startTest();
		List<MockSoqlTest.SampleWrapper> results = (List<MockSoqlTest.SampleWrapper>) soql
			?.query(List<MockSoqlTest.SampleWrapper>.class);
		Integer queryCount = Limits.getQueries();
		Test.stopTest();

		Assert.areEqual(0, queryCount, 'Actually executed SOQL');
		Integer numResults = results?.size();
		Assert.areEqual(mockResults?.size(), numResults, 'Wrong # of results returned');
		for (Integer index = 0; index < numResults; index++) {
			MockSoqlTest.assertSameWrapper(mockResults?.get(index), results?.get(index));
		}
	}

	@IsTest
	private static void shouldHandleErrorsWithMockAndCast() {
		MockSoql soql = MockSoqlTest.initUserCountByProfileQuery();
		System.TypeException injectedError = new System.TypeException();
		soql?.setMock()?.withError(injectedError);
		System.TypeException caught;

		Test.startTest();
		try {
			soql?.query(List<MockSoqlTest.SampleWrapper>.class);
			Assert.fail('The injected exception was not thrown');
		} catch (System.TypeException error) {
			caught = error;
		}
		Integer queryCount = Limits.getQueries();
		Test.stopTest();

		Assert.areEqual(0, queryCount, 'Actually executed SOQL');
		Boolean hasQuery = caught?.getMessage()?.contains(soql?.toString());
		Assert.areEqual(true, hasQuery, 'Did not append query to error');
	}

	@IsTest
	private static void shouldUseCustomSimulatorMocks() {
		MockSoql soql = (MockSoql) DatabaseLayer.Soql
			?.newQuery(Task.SObjectType)
			?.addSelect(Task.WhatId)
			?.addSelect(Task.WhoId);
		MockSoql.Simulator simulator = new MockSoqlTest.CustomTaskSimulator();
		soql?.setMock(simulator);
		Account mockAccount = (Account) new MockRecord(Account.SObjectType)?.toSObject();
		DatabaseLayer.Dml?.doInsert(mockAccount);
		Contact mockContact = (Contact) new MockRecord(Contact.SObjectType)
			?.setField(Contact.AccountId, mockAccount?.Id)
			?.toSObject();
		DatabaseLayer.Dml?.doInsert(mockContact);

		Test.startTest();
		List<Task> tasks = soql?.query();
		Test.stopTest();

		Assert.areEqual(1, tasks?.size(), 'Wrong # of tasks: expected one per inserted Contact');
		Task firstTask = tasks?.get(0);
		Assert.areEqual(mockAccount?.Id, firstTask?.WhatId, 'Wrong WhatId');
		Assert.areEqual(mockContact?.Id, firstTask?.WhoId, 'Wrong WhoId');
	}

	@IsTest
	private static void shouldSetGlobalMock() {
		MockSoql soql = (MockSoql) DatabaseLayer.Soql?.newQuery(Account.SObjectType);
		Account mockAccount = (Account) new MockRecord(Account.SObjectType)?.withId()?.toSObject();
		MockSoql.setGlobalMock()?.withResults(new List<Account>{ mockAccount });

		Test.startTest();
		List<Account> accounts = soql?.query();
		Test.stopTest();

		Assert.areEqual(1, accounts?.size(), 'Wrong # of Accounts returned');
		Assert.areEqual(mockAccount?.Id, accounts?.get(0)?.Id, 'Wrong Account returned');
	}

	@IsTest
	private static void shouldIgnoreGlobalMockIfSpecificSimulatorAssignedToQuery() {
		MockSoql soql = (MockSoql) DatabaseLayer.Soql?.newQuery(Account.SObjectType);
		Account globalAccount = (Account) new MockRecord(Account.SObjectType)?.withId()?.toSObject();
		MockSoql.setGlobalMock()?.withResults(new List<Account>{ globalAccount });
		Account queryAccount = (Account) new MockRecord(Account.SObjectType)?.withId()?.toSObject();
		soql?.setMock()?.withResults(new List<Account>{ queryAccount });

		Test.startTest();
		List<Account> accounts = soql?.query();
		Test.stopTest();

		Assert.areEqual(1, accounts?.size(), 'Wrong # of Accounts returned');
		Assert.areEqual(queryAccount?.Id, accounts?.get(0)?.Id, 'Wrong Account returned');
	}

	@IsTest
	private static void shouldIntelligentlyReturnAccountQueryResults() {
		MockSoql accountQuery = (MockSoql) DatabaseLayer.Soql?.newQuery(Account.SObjectType);
		MockSoql.Simulator simulator = new MockSoqlTest.DynamicSimulator();
		MockSoql.setGlobalMock(simulator);

		Test.startTest();
		List<Account> accounts = (List<Account>) accountQuery?.query();
		Test.stopTest();

		Assert.areEqual(1, accounts?.size(), 'Wrong # of Accounts returned');
		Assert.areEqual('Foo', accounts?.get(0)?.Name, 'Wrong Account details');
	}

	@IsTest
	private static void shouldIntelligentlyReturnCaseQueryResults() {
		MockSoql caseQuery = (MockSoql) DatabaseLayer.Soql?.newQuery(Case.SObjectType);
		MockSoql.Simulator simulator = new MockSoqlTest.DynamicSimulator();
		MockSoql.setGlobalMock(simulator);

		Test.startTest();
		List<Case> cases = (List<Case>) caseQuery?.query();
		Test.stopTest();

		Assert.areEqual(1, cases?.size(), 'Wrong # of Cases returned');
		Assert.areEqual('12345678', cases?.get(0)?.CaseNumber, 'Wrong Case details');
	}

	@IsTest
	private static void shouldReturnEmptyAggregateResultsIfNoMocks() {
		MockSoql soql = (MockSoql) DatabaseLayer.Soql?.newQuery(Account.SObjectType);

		Test.startTest();
		List<Soql.AggregateResult> aggregateResults = soql?.aggregateQuery();
		Test.stopTest();

		Assert.areEqual(true, aggregateResults?.isEmpty(), 'aggregateQuery() returned results');
	}

	@IsTest
	private static void shouldReturnZeroCountIfNoMocks() {
		MockSoql soql = (MockSoql) DatabaseLayer.Soql?.newQuery(Account.SObjectType);

		Test.startTest();
		Integer countResults = soql?.countQuery();
		Test.stopTest();

		Assert.areEqual(0, countResults, 'countQuery() returned results');
	}

	@IsTest
	private static void shouldReturnEmptyQueryLocatorIfNoMocks() {
		MockSoql soql = (MockSoql) DatabaseLayer.Soql?.newQuery(Account.SObjectType);

		Test.startTest();
		Soql.QueryLocator locator = soql?.getQueryLocator();
		Test.stopTest();

		System.Iterator<SObject> locatorIterator = locator?.iterator();
		Assert.areEqual(false, locatorIterator?.hasNext(), 'getQueryLocator() returned results');
	}

	@IsTest
	private static void shouldReturnEmptyListIfNoMocks() {
		MockSoql soql = (MockSoql) DatabaseLayer.Soql?.newQuery(Account.SObjectType);

		Test.startTest();
		List<SObject> queryResults = soql?.query();
		Test.stopTest();

		Assert.areEqual(true, queryResults?.isEmpty(), 'query() returned results');
	}

	@IsTest
	private static void shouldReturnNullFirstResultIfNoMocks() {
		MockSoql soql = (MockSoql) DatabaseLayer.Soql?.newQuery(Account.SObjectType);

		Test.startTest();
		SObject queryFirstResult = soql?.queryFirst();
		Test.stopTest();

		Assert.areEqual(null, queryFirstResult, 'queryFirst() returned result');
	}

	@IsTest
	private static void shouldReturnEmptyCastResultsIfNoMocks() {
		MockSoql soql = (MockSoql) DatabaseLayer.Soql?.newQuery(Account.SObjectType);

		Test.startTest();
		List<MockSoqlTest.SampleWrapper> queryCastResults = (List<MockSoqlTest.SampleWrapper>) soql
			?.query(List<MockSoqlTest.SampleWrapper>.class);
		Test.stopTest();

		Assert.areEqual(true, queryCastResults?.isEmpty(), 'query(Type) returned results');
	}

	@IsTest
	private static void shouldRunPreAndPostProcessorPluginLogic() {
		DatabaseLayerTestUtils.initDmlAndSoqlPlugins(DatabaseLayerTestUtils.SamplePlugin.class.getName());

		Test.startTest();
		DatabaseLayer.Soql?.newQuery(User.SObjectType)?.setRowLimit(1)?.toSoql()?.query();
		Test.stopTest();

		Assert.areEqual(1, DatabaseLayerTestUtils.SoqlPluginSpy.numPreCalls, 'Wrong number of pre-soql plugin calls');
		Assert.areEqual(
			0,
			DatabaseLayerTestUtils.SoqlPluginSpy.numErrorCalls,
			'Wrong number of soql error plugin calls'
		);
		Assert.areEqual(1, DatabaseLayerTestUtils.SoqlPluginSpy.numPostCalls, 'Wrong number of post-soql plugin calls');
	}

	@IsTest
	private static void shouldRunPluginsOnceForAQueryLocator() {
		DatabaseLayerTestUtils.initDmlAndSoqlPlugins(DatabaseLayerTestUtils.SamplePlugin.class.getName());
		Soql soql = DatabaseLayer.Soql?.newQuery(User.SObjectType)?.setRowLimit(1)?.toSoql();

		Test.startTest();
		soql?.getQueryLocator();
		Test.stopTest();

		Assert.areEqual(1, DatabaseLayerTestUtils.SoqlPluginSpy.numPreCalls, 'Wrong number of pre-soql plugin calls');
		Assert.areEqual(1, DatabaseLayerTestUtils.SoqlPluginSpy.numPostCalls, 'Wrong number of post-soql plugin calls');
	}

	@IsTest
	private static void shouldRunPluginErrorLogic() {
		DatabaseLayerTestUtils.initDmlAndSoqlPlugins(DatabaseLayerTestUtils.SamplePlugin.class.getName());
		MockSoql.setGlobalMock()?.withError();

		Test.startTest();
		try {
			DatabaseLayer.Soql?.newQuery(Account.SObjectType)?.toSoql()?.query();
			Assert.fail('Did not throw an Exception');
		} catch (Exception expected) {
			// As expected...
		}
		Test.stopTest();

		Assert.areEqual(1, DatabaseLayerTestUtils.SoqlPluginSpy.numPreCalls, 'Wrong number of pre-soql plugin calls');
		Assert.areEqual(
			1,
			DatabaseLayerTestUtils.SoqlPluginSpy.numErrorCalls,
			'Wrong number of soql error plugin calls'
		);
		Assert.areEqual(0, DatabaseLayerTestUtils.SoqlPluginSpy.numPostCalls, 'Wrong number of post-soql plugin calls');
	}

	@IsTest
	private static void shouldNotRunProcessorLogicIfInvalidApexClassDefined() {
		DatabaseLayerTestUtils.initDmlAndSoqlPlugins('an obviously invalid apex class name');

		Test.startTest();
		DatabaseLayer.Soql?.newQuery(User.SObjectType)?.setRowLimit(1)?.toSoql()?.query();
		Test.stopTest();

		Assert.areEqual(0, DatabaseLayerTestUtils.SoqlPluginSpy.numPreCalls, 'Wrong number of pre-soql plugin calls');
		Assert.areEqual(
			0,
			DatabaseLayerTestUtils.SoqlPluginSpy.numErrorCalls,
			'Wrong number of soql error plugin calls'
		);
		Assert.areEqual(0, DatabaseLayerTestUtils.SoqlPluginSpy.numPostCalls, 'Wrong number of post-soql plugin calls');
	}

	@IsTest
	private static void shouldNotRunProcessorLogicIfNoValueDefined() {
		DatabaseLayerTestUtils.initDmlAndSoqlPlugins(null);

		Test.startTest();
		DatabaseLayer.Soql?.newQuery(User.SObjectType)?.setRowLimit(1)?.toSoql()?.query();
		Test.stopTest();

		Assert.areEqual(0, DatabaseLayerTestUtils.SoqlPluginSpy.numPreCalls, 'Wrong number of pre-soql plugin calls');
		Assert.areEqual(
			0,
			DatabaseLayerTestUtils.SoqlPluginSpy.numErrorCalls,
			'Wrong number of soql error plugin calls'
		);
		Assert.areEqual(0, DatabaseLayerTestUtils.SoqlPluginSpy.numPostCalls, 'Wrong number of post-soql plugin calls');
	}

	@IsTest
	private static void shouldNotRunProcessorLogicIfNoSettingsDefined() {
		MockCmdt.mock(DatabaseLayerParameter__mdt.SObjectType);
		DatabaseLayer.Plugins?.init();

		Test.startTest();
		DatabaseLayer.Soql?.newQuery(User.SObjectType)?.setRowLimit(1)?.toSoql()?.query();
		Test.stopTest();

		Assert.areEqual(0, DatabaseLayerTestUtils.SoqlPluginSpy.numPreCalls, 'Wrong number of pre-soql plugin calls');
		Assert.areEqual(
			0,
			DatabaseLayerTestUtils.SoqlPluginSpy.numErrorCalls,
			'Wrong number of soql error plugin calls'
		);
		Assert.areEqual(0, DatabaseLayerTestUtils.SoqlPluginSpy.numPostCalls, 'Wrong number of post-soql plugin calls');
	}

	// **** HELPER **** //
	/**
	 * @description Builds new accounts with numbered names
	 * @param numAccounts The number of accounts to build
	 * @return The accounts, without Ids
	 */
	private static List<Account> initAccounts(Integer numAccounts) {
		List<Account> accounts = new List<Account>{};
		for (Integer index = 0; index < numAccounts; index++) {
			Account account = new Account(Name = 'Test Account #' + (index + 1));
			accounts?.add(account);
		}
		return accounts;
	}

	/**
	 * @description Compares the unaliased columns, the only ones the mock results set
	 * @param expectedResult The mocked result
	 * @param actualResult The result the query returned
	 */
	private static void assertSameAggregateValues(
		Soql.AggregateResult expectedResult,
		Soql.AggregateResult actualResult
	) {
		// AggregateResults assigns unaliased fields with an expr_N_ key, where _N_ is the column index
		for (String key : new Set<String>{ 'expr0', 'expr1' }) {
			Assert.areEqual(expectedResult?.get(key), actualResult?.get(key), key + ': Wrong value');
		}
	}

	/**
	 * @description Checks the iterator has another record, then that the record isn't null
	 * @param iterator The query locator's iterator
	 * @param position The record's index, for the assertion messages
	 */
	private static void assertNextRecord(System.Iterator<SObject> iterator, Integer position) {
		String progress = position + '/' + NUM_ACCOUNTS;
		Assert.areEqual(true, iterator?.hasNext(), progress + ': Iterator should hasNext()');
		Account account = (Account) iterator?.next();
		Assert.areNotEqual(null, account, progress + ': Iterator returned null record');
	}

	/**
	 * @description Compares field by field, since a deserialized wrapper is a different instance
	 * @param expectedResult The mocked wrapper
	 * @param actualResult The wrapper the query returned
	 */
	private static void assertSameWrapper(
		MockSoqlTest.SampleWrapper expectedResult,
		MockSoqlTest.SampleWrapper actualResult
	) {
		Assert.areEqual(expectedResult?.profileName, actualResult?.profileName, 'Wrong profileName');
		Assert.areEqual(expectedResult?.numRecords, actualResult?.numRecords, 'Wrong numRecords');
	}

	/**
	 * @description Builds an aggregate query that counts users by profile name
	 * @return The query, which uses mock SOQL
	 */
	private static MockSoql initUserCountByProfileQuery() {
		Soql.Aggregation count = new Soql.Aggregation(Soql.Function.COUNT, User.Id);
		Soql.ParentField profileName = new Soql.ParentField(User.ProfileId, Profile.Name);
		return (MockSoql) DatabaseLayer.useMockSoql()
			?.newQuery(User.SObjectType)
			?.addSelect(profileName)
			?.addSelect(count)
			?.addGroupBy(profileName);
	}

	/** @description Shows a simulator that builds its results from records MockDml registered */
	private class CustomTaskSimulator implements MockSoql.Simulator {
		/**
		 * @description Returns one Task for each Contact that MockDml inserted
		 * @param queryToMock The SOQL query being mocked
		 * @return List of Task objects based on inserted Contact records
		 */
		public List<Object> simulateQuery(Soql queryToMock) {
			List<Task> results = new List<Task>{};
			List<Contact> contacts = (List<Contact>) MockDml.INSERTED?.getRecords(Contact.SObjectType);
			for (Contact contact : contacts) {
				Task task = (Task) new MockRecord(Task.SObjectType)
					?.setField(Task.Subject, 'Introductory Call')
					?.setField(Task.WhatId, contact?.AccountId)
					?.setField(Task.WhoId, contact?.Id)
					?.withId()
					?.toSObject();
				results?.add(task);
			}
			return results;
		}
	}

	/** @description Shows a global simulator that returns different records for each FROM object */
	private class DynamicSimulator implements MockSoql.Simulator {
		/**
		 * @description Dynamically simulates query results based on the SObject type being queried
		 * @param queryToMock The SOQL query being mocked
		 * @return List of mock records based on the queried SObject type
		 */
		public List<Object> simulateQuery(Soql queryToMock) {
			String entity = queryToMock?.entity;
			if (entity == Account.SObjectType.toString()) {
				Account mockAccount = (Account) new MockRecord(Account.SObjectType)
					?.setField(Account.Name, 'Foo')
					?.withId()
					?.toSObject();
				return new List<Account>{ mockAccount };
			} else if (entity == Case.SObjectType.toString()) {
				Case mockCase = (Case) new MockRecord(Case.SObjectType)
					?.setField(Case.CaseNumber, '12345678')
					?.withId()
					?.toSObject();
				return new List<Case>{ mockCase };
			} else {
				return new List<SObject>{};
			}
		}
	}

	/** @description A custom type that query(Type) results deserialize into */
	private class SampleWrapper {
		/** @description The number of users with the profile */
		public Integer numRecords;
		/** @description The profile's name */
		public String profileName;

		/**
		 * @description Wraps profile name and record count data for testing purposes
		 * @param profileName The profile name to wrap
		 * @param numRecords The number of records to wrap
		 * @return This SampleWrapper instance for method chaining
		 */
		public SampleWrapper wrap(String profileName, Integer numRecords) {
			this.profileName = profileName;
			this.numRecords = numRecords;
			return this;
		}
	}
}
