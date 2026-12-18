@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveRunAs')
@IsTest
private class DatabaseLayerLimitsTest {
	@IsTest
	private static void shouldAllowTheLastQuery() {
		DatabaseLayerTestUtils.FakeLimits fake = DatabaseLayerTestUtils.useFakeLimits();
		fake.queries = Limits.getLimitQueries() - 1;
		Exception caught;

		Test.startTest();
		try {
			DatabaseLayer.Utils.Limits.checkQueries(0);
		} catch (Exception error) {
			caught = error;
		}
		Test.stopTest();

		Assert.isNull(caught, 'Blocked the last query');
	}

	@IsTest
	private static void shouldAllowTheLastDmlRows() {
		DatabaseLayerTestUtils.FakeLimits fake = DatabaseLayerTestUtils.useFakeLimits();
		fake.dmlRows = Limits.getLimitDmlRows() - 2;
		Exception caught;

		Test.startTest();
		try {
			DatabaseLayer.Utils.Limits.checkDml(2);
		} catch (Exception error) {
			caught = error;
		}
		Test.stopTest();

		Assert.isNull(caught, 'Blocked the last DML rows');
	}

	@IsTest
	private static void shouldBlockAFetchPastTheQueryLimit() {
		DatabaseLayerTestUtils.FakeLimits fake = DatabaseLayerTestUtils.useFakeLimits();
		fake.queries = Limits.getLimitQueries();
		Integer expected = fake.queries + 1;
		Exception caught;

		Test.startTest();
		try {
			DatabaseLayer.Utils.Limits.checkFetch(1);
			Assert.fail('Did not throw a DatabaseLayer.LimitException');
		} catch (DatabaseLayer.LimitException error) {
			caught = error;
		}
		Test.stopTest();

		Assert.areEqual('Too many SOQL queries: ' + expected, caught?.getMessage(), 'Wrong message');
	}

	@IsTest
	private static void shouldBlockSubqueriesPastTheAggregateQueryLimit() {
		DatabaseLayerTestUtils.FakeLimits fake = DatabaseLayerTestUtils.useFakeLimits();
		fake.aggregateQueries = Limits.getLimitAggregateQueries() - 1;
		Integer expected = fake.aggregateQueries + 2;
		Exception caught;

		Test.startTest();
		try {
			DatabaseLayer.Utils.Limits.checkQueries(2);
			Assert.fail('Did not throw a DatabaseLayer.LimitException');
		} catch (DatabaseLayer.LimitException error) {
			caught = error;
		}
		Test.stopTest();

		Assert.areEqual('Too many aggregate queries: ' + expected, caught?.getMessage(), 'Wrong message');
	}

	@IsTest
	private static void shouldBlockAFetchPastTheQueryRowLimit() {
		DatabaseLayerTestUtils.FakeLimits fake = DatabaseLayerTestUtils.useFakeLimits();
		fake.queryRows = Limits.getLimitQueryRows() - 1;
		Integer expected = fake.queryRows + 2;
		Exception caught;

		Test.startTest();
		try {
			DatabaseLayer.Utils.Limits.checkFetch(2);
			Assert.fail('Did not throw a DatabaseLayer.LimitException');
		} catch (DatabaseLayer.LimitException error) {
			caught = error;
		}
		Test.stopTest();

		Assert.areEqual('Too many query rows: ' + expected, caught?.getMessage(), 'Wrong message');
	}
}
