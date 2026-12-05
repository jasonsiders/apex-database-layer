@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveRunAs')
@IsTest
private class InvocableDmlUpdateRecordsTest {
	static {
		// Custom metadata actually defined in the org should not interfere with this test:
		MockCmdt.mock(DatabaseLayerParameter__mdt.SObjectType);
	}

	// **** TESTS **** //
	@IsTest
	private static void shouldUpdateRecordsAndReportErrors() {
		Account valid = new Account(Name = 'Before');
		Account invalid = new Account(Name = 'Before');
		List<Account> accounts = new List<Account>{ valid, invalid };
		insert accounts;
		valid.Name = 'After';
		// Account.Name is required, so the 2nd record will fail:
		invalid.Name = null;
		InvocableDml.Input input = new InvocableDml.Input();
		input.allOrNone = false;
		input.recordCollection = accounts;

		Test.startTest();
		InvocableDml.Output output = InvocableDmlUpdateRecordsTest.invoke(input);
		Test.stopTest();

		InvocableDmlResult success = output?.resultCollection?.get(0);
		InvocableDmlResult failure = output?.resultCollection?.get(1);
		Assert.isTrue(success?.isSuccess, 'Valid record failed: ' + success?.errors);
		Assert.areEqual(accounts?.get(0)?.Id, success?.id, 'Result does not match its record');
		Assert.isFalse(failure?.isSuccess, 'Invalid record succeeded');
		Assert.isTrue(
			failure?.errors?.get(0)?.startsWith('REQUIRED_FIELD_MISSING: '),
			'Wrong error: ' + failure?.errors
		);
		Assert.areEqual(1, [SELECT COUNT() FROM Account WHERE Name = 'After'], 'Valid record was not updated');
	}

	@IsTest
	private static void shouldThrowOnRecordListedTwice() {
		Account existing = new Account(Name = 'Test');
		insert existing;
		InvocableDml.Input input = new InvocableDml.Input();
		input.record = new Account(Id = existing?.Id);
		List<InvocableDml.Input> inputs = new List<InvocableDml.Input>{ input, input };

		Test.startTest();
		Exception caughtError;
		try {
			InvocableDmlUpdateRecords.invoke(inputs);
		} catch (System.ListException error) {
			caughtError = error;
		}
		Test.stopTest();

		// Like a DML statement, the operation rejects an Id listed twice:
		Assert.isNotNull(caughtError, 'Did not throw a System.ListException');
	}

	@IsTest
	private static void shouldApplyAllOptions() {
		DatabaseLayer.useMockDml();
		DatabaseLayerTestUtils.initDmlAndSoqlPlugins(DatabaseLayerTestUtils.SamplePlugin.class.getName());
		InvocableDml.Input input = new InvocableDml.Input();
		input.accessLevel = 'SYSTEM_MODE';
		input.allOrNone = false;
		input.allowFieldTruncation = true;
		input.record = new Account(Id = MockRecord.initRecordId(Account.SObjectType), Name = 'Test');

		Test.startTest();
		InvocableDmlUpdateRecordsTest.invoke(input);
		Test.stopTest();

		Dml.Request request = DatabaseLayerTestUtils.DmlPluginSpy?.lastDmlRequest;
		Assert.areEqual(Dml.Operation.DO_UPDATE, request?.operation, 'Wrong operation');
		Assert.areEqual(System.AccessLevel.SYSTEM_MODE, request?.accessLevel, 'Wrong access level');
		Assert.isFalse(request?.options?.OptAllOrNone, 'Wrong OptAllOrNone');
		Assert.isTrue(request?.options?.AllowFieldTruncation, 'Wrong AllowFieldTruncation');
		Assert.areEqual(1, MockDml.UPDATED?.getRecords(Account.SObjectType)?.size(), 'Wrong # of updated records');
	}

	@IsTest
	private static void shouldApplySharingInSystemModeByDefault() {
		InvocableDml.Input input = InvocableDmlUpdateRecordsTest.initHiddenTaskInput();
		User viewer = DatabaseLayerTestUtils.insertUser('Standard User');
		InvocableDml.Output output;

		Test.startTest();
		System.runAs(viewer) {
			output = InvocableDmlUpdateRecordsTest.invoke(input);
		}
		Test.stopTest();

		InvocableDmlResult result = output?.resultCollection?.get(0);
		Assert.isFalse(result?.isSuccess, 'SYSTEM_MODE ignored sharing without the parameter');
	}

	@IsTest
	private static void shouldApplySharingWhenParameterIsFalse() {
		DatabaseLayerParameter__mdt parameter = new DatabaseLayerParameter__mdt(
			DeveloperName = 'InvocableDmlSystemModeWithoutSharing',
			Value__c = 'false'
		);
		MockCmdt.mock(DatabaseLayerParameter__mdt.SObjectType)?.add(parameter);
		DatabaseLayer.Utils.Plugins.init();
		InvocableDml.Input input = new InvocableDml.Input();
		input.accessLevel = 'SYSTEM_MODE';

		Test.startTest();
		Boolean isWithoutSharing = input?.isWithoutSharing();
		Test.stopTest();

		Assert.isFalse(isWithoutSharing, 'SYSTEM_MODE ignored sharing with the parameter set to false');
	}

	@IsTest
	private static void shouldIgnoreSharingInSystemModeWhenConfigured() {
		DatabaseLayerParameter__mdt parameter = new DatabaseLayerParameter__mdt(
			DeveloperName = 'InvocableDmlSystemModeWithoutSharing',
			Value__c = 'true'
		);
		MockCmdt.mock(DatabaseLayerParameter__mdt.SObjectType)?.add(parameter);
		DatabaseLayer.Utils.Plugins.init();
		InvocableDml.Input input = InvocableDmlUpdateRecordsTest.initHiddenTaskInput();
		User viewer = DatabaseLayerTestUtils.insertUser('Standard User');
		InvocableDml.Output output;

		Test.startTest();
		System.runAs(viewer) {
			output = InvocableDmlUpdateRecordsTest.invoke(input);
		}
		Test.stopTest();

		InvocableDmlResult result = output?.resultCollection?.get(0);
		Assert.isTrue(result?.isSuccess, 'SYSTEM_MODE applied sharing: ' + result?.errors);
	}

	// **** HELPER **** //
	private static InvocableDml.Output invoke(InvocableDml.Input input) {
		List<InvocableDml.Input> inputs = new List<InvocableDml.Input>{ input };
		return InvocableDmlUpdateRecords.invoke(inputs)?.get(0);
	}

	/**
	 * @description Activities are private by default, so another user can't see this task unless sharing is ignored
	 * @return A SYSTEM_MODE, partial-success input that renames the task
	 */
	private static InvocableDml.Input initHiddenTaskInput() {
		Task hidden = new Task(Subject = 'Hidden');
		insert hidden;
		hidden.Subject = 'Renamed';
		InvocableDml.Input input = new InvocableDml.Input();
		input.accessLevel = 'SYSTEM_MODE';
		input.allOrNone = false;
		input.recordCollection = new List<Task>{ hidden };
		return input;
	}
}
