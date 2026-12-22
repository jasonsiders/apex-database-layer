@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveRunAs')
@IsTest
private class InvocableDmlEmptyRecycleBinTest {
	static {
		// Custom metadata actually defined in the org should not interfere with this test:
		MockCmdt.mock(DatabaseLayerParameter__mdt.SObjectType);
	}

	// **** TESTS **** //
	@IsTest
	private static void shouldPurgeDeletedRecordsAndReportErrors() {
		List<Account> accounts = new List<Account>{ new Account(Name = 'Deleted'), new Account(Name = 'Live') };
		insert accounts;
		// The 2nd record isn't in the Recycle Bin, so purging it will fail:
		delete accounts?.get(0);
		InvocableDml.Input input = new InvocableDml.Input();
		input.recordCollection = accounts;

		Test.startTest();
		InvocableDml.Output output = InvocableDmlEmptyRecycleBinTest.invoke(input);
		Test.stopTest();

		InvocableDmlResult success = output?.resultCollection?.get(0);
		InvocableDmlResult failure = output?.resultCollection?.get(1);
		Assert.isTrue(success?.isSuccess, 'Valid record failed: ' + success?.errors);
		Assert.areEqual(accounts?.get(0)?.Id, success?.id, 'Result does not match its record');
		// Successful EmptyRecycleBinResults have null errors, unlike other results:
		Assert.isTrue(success?.errors?.isEmpty(), 'Success has errors: ' + success?.errors);
		Assert.isFalse(failure?.isSuccess, 'Invalid record succeeded');
		Boolean isInvalidId = failure?.errors?.get(0)?.startsWith('INVALID_ID_FIELD: ');
		Assert.isTrue(isInvalidId, 'Wrong error: ' + failure?.errors);
	}

	@IsTest
	private static void shouldUseDatabaseLayer() {
		DatabaseLayer.useMockDml();
		InvocableDml.Input input = new InvocableDml.Input();
		Id accountId = MockRecord.initRecordId(Account.SObjectType);
		input.record = new Account(Id = accountId);

		Test.startTest();
		InvocableDmlEmptyRecycleBinTest.invoke(input);
		Test.stopTest();

		List<SObject> purged = MockDml.PURGED?.getRecords(Account.SObjectType);
		Assert.areEqual(1, purged?.size(), 'Wrong # of purged records');
	}

	// **** HELPER **** //
	/**
	 * @description Runs the action for a single interview, since most tests need only one
	 * @param input The interview's input
	 * @return The interview's output
	 */
	private static InvocableDml.Output invoke(InvocableDml.Input input) {
		List<InvocableDml.Input> inputs = new List<InvocableDml.Input>{ input };
		return InvocableDmlEmptyRecycleBin.invoke(inputs)?.get(0);
	}
}
