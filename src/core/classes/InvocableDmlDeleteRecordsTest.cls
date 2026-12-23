@IsTest
private class InvocableDmlDeleteRecordsTest {
	static {
		// Custom metadata actually defined in the org should not interfere with this test:
		MockCmdt.mock(DatabaseLayerParameter__mdt.SObjectType);
	}

	// **** TESTS **** //
	@IsTest
	private static void shouldDeleteRecordsAndReportErrors() {
		List<Account> accounts = new List<Account>{ new Account(Name = 'Live'), new Account(Name = 'Deleted') };
		insert accounts;
		// The 2nd record is already deleted, so deleting it again will fail:
		delete accounts?.get(1);
		InvocableDml.Input input = new InvocableDml.Input();
		input.allOrNone = false;
		input.recordCollection = accounts;

		Test.startTest();
		InvocableDml.Output output = InvocableDmlDeleteRecordsTest.invoke(input);
		Test.stopTest();

		InvocableDmlResult success = output?.resultCollection?.get(0);
		InvocableDmlResult failure = output?.resultCollection?.get(1);
		Assert.isTrue(success?.isSuccess, 'Valid record failed: ' + success?.errors);
		Assert.areEqual(accounts?.get(0)?.Id, success?.id, 'Result does not match its record');
		Assert.isFalse(failure?.isSuccess, 'Invalid record succeeded');
		Boolean isAlreadyDeleted = failure?.errors?.get(0)?.startsWith('ENTITY_IS_DELETED: ');
		Assert.isTrue(isAlreadyDeleted, 'Wrong error: ' + failure?.errors);
		Integer numRemaining = [SELECT COUNT() FROM Account];
		Assert.areEqual(0, numRemaining, 'Valid record was not deleted');
	}

	@IsTest
	private static void shouldDeleteRecordThatEachInterviewLists() {
		Account existing = new Account(Name = 'Test');
		insert existing;
		InvocableDml.Input first = new InvocableDml.Input();
		first.record = new Account(Id = existing?.Id);
		InvocableDml.Input second = new InvocableDml.Input();
		second.record = new Account(Id = existing?.Id);
		List<InvocableDml.Input> inputs = new List<InvocableDml.Input>{ first, second };

		Test.startTest();
		// The platform rejects an Id listed twice in one operation, so this only succeeds with the Id listed once:
		List<InvocableDml.Output> outputs = InvocableDmlDeleteRecords.invoke(inputs);
		Test.stopTest();

		InvocableDmlResult firstResult = outputs?.get(0)?.result;
		InvocableDmlResult secondResult = outputs?.get(1)?.result;
		Assert.isTrue(firstResult?.isSuccess, 'First interview failed: ' + firstResult?.errors);
		Assert.isTrue(secondResult?.isSuccess, 'Second interview failed: ' + secondResult?.errors);
		Integer numRemaining = [SELECT COUNT() FROM Account];
		Assert.areEqual(0, numRemaining, 'Record was not deleted');
	}

	@IsTest
	private static void shouldApplySettings() {
		DatabaseLayerTestUtils.mockParameter('InvocableDmlSystemMode', 'true');
		DatabaseLayer.useMockDml();
		DatabaseLayerTestUtils.initDmlAndSoqlPlugins(DatabaseLayerTestUtils.SamplePlugin.class.getName());
		InvocableDml.Input input = new InvocableDml.Input();
		input.accessLevel = 'SYSTEM_MODE';
		input.allOrNone = false;
		Id accountId = MockRecord.initRecordId(Account.SObjectType);
		input.record = new Account(Id = accountId);

		Test.startTest();
		InvocableDmlDeleteRecordsTest.invoke(input);
		Test.stopTest();

		Dml.Request request = DatabaseLayerTestUtils.DmlPluginSpy?.lastDmlRequest;
		Assert.areEqual(Dml.Operation.DO_DELETE, request?.operation, 'Wrong operation');
		Assert.areEqual(System.AccessLevel.SYSTEM_MODE, request?.accessLevel, 'Wrong access level');
		Assert.isFalse(request?.allOrNone, 'Wrong allOrNone');
		List<SObject> deleted = MockDml.DELETED?.getRecords(Account.SObjectType);
		Assert.areEqual(1, deleted?.size(), 'Wrong # of deleted records');
	}

	// **** HELPER **** //
	/**
	 * @description Runs the action for a single interview, since most tests need only one
	 * @param input The interview's input
	 * @return The interview's output
	 */
	private static InvocableDml.Output invoke(InvocableDml.Input input) {
		List<InvocableDml.Input> inputs = new List<InvocableDml.Input>{ input };
		return InvocableDmlDeleteRecords.invoke(inputs)?.get(0);
	}
}
