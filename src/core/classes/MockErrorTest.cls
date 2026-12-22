@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveRunAs')
@IsTest
private class MockErrorTest {
	// **** TESTS **** //
	@IsTest
	private static void shouldConstructDatabaseError() {
		MockError mock = new MockError();

		Test.startTest();
		Database.Error error = mock?.toDatabaseError();
		Test.stopTest();

		Assert.isNotNull(error?.getMessage(), 'Missing message');
		Assert.isNotNull(error?.getStatusCode(), 'Missing status code');
	}

	@IsTest
	private static void shouldConstructDatabaseErrorWithCustomException() {
		Exception customError = new System.HandledException('Testing 123');
		MockError mock = new MockError(customError);

		Test.startTest();
		Database.Error error = mock?.toDatabaseError();
		Test.stopTest();

		Assert.areEqual(customError?.getMessage(), error?.getMessage(), 'Wrong message');
		Assert.isNotNull(error?.getStatusCode(), 'Missing status code');
	}

	@IsTest
	private static void shouldConvertToDmlException() {
		MockError mock = new MockError();

		Test.startTest();
		Exception error = mock?.toDmlException();
		Test.stopTest();

		Boolean hasDmlMessage = error?.getMessage()?.startsWith('DML failed');
		Assert.isInstanceOfType(error, System.DmlException.class, 'Not a DML Exception');
		Assert.isTrue(hasDmlMessage, 'Missing message');
	}
}
