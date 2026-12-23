@IsTest
private class InvocableDmlUndeleteRecordsTest {
	static {
		// Custom metadata actually defined in the org should not interfere with this test:
		MockCmdt.mock(DatabaseLayerParameter__mdt.SObjectType);
	}

	// **** TESTS **** //
	@IsTest
	private static void shouldUndeleteRecordsAndReportErrors() {
		List<Account> accounts = new List<Account>{ new Account(Name = 'Deleted'), new Account(Name = 'Live') };
		insert accounts;
		// The 2nd record isn't in the Recycle Bin, so undeleting it will fail:
		delete accounts?.get(0);
		InvocableDml.Input input = new InvocableDml.Input();
		input.allOrNone = false;
		input.recordCollection = accounts;

		Test.startTest();
		InvocableDml.Output output = InvocableDmlUndeleteRecordsTest.invoke(input);
		Test.stopTest();

		InvocableDmlResult success = output?.resultCollection?.get(0);
		InvocableDmlResult failure = output?.resultCollection?.get(1);
		Assert.isTrue(success?.isSuccess, 'Valid record failed: ' + success?.errors);
		Assert.areEqual(accounts?.get(0)?.Id, success?.id, 'Result does not match its record');
		Assert.isFalse(failure?.isSuccess, 'Invalid record succeeded');
		Boolean isNotInRecycleBin = failure?.errors?.get(0)?.startsWith('UNDELETE_FAILED: ');
		Assert.isTrue(isNotInRecycleBin, 'Wrong error: ' + failure?.errors);
		Integer numLive = [SELECT COUNT() FROM Account];
		Assert.areEqual(2, numLive, 'Valid record was not undeleted');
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
		InvocableDmlUndeleteRecordsTest.invoke(input);
		Test.stopTest();

		Dml.Request request = DatabaseLayerTestUtils.DmlPluginSpy?.lastDmlRequest;
		Assert.areEqual(Dml.Operation.DO_UNDELETE, request?.operation, 'Wrong operation');
		Assert.areEqual(System.AccessLevel.SYSTEM_MODE, request?.accessLevel, 'Wrong access level');
		Assert.isFalse(request?.allOrNone, 'Wrong allOrNone');
		List<SObject> undeleted = MockDml.UNDELETED?.getRecords(Account.SObjectType);
		Assert.areEqual(1, undeleted?.size(), 'Wrong # of undeleted records');
	}

	// **** HELPER **** //
	/**
	 * @description Runs the action for a single interview, since most tests need only one
	 * @param input The interview's input
	 * @return The interview's output
	 */
	private static InvocableDml.Output invoke(InvocableDml.Input input) {
		List<InvocableDml.Input> inputs = new List<InvocableDml.Input>{ input };
		return InvocableDmlUndeleteRecords.invoke(inputs)?.get(0);
	}
}
