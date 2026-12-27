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
		Boolean isMissingName = failure?.errors?.get(0)?.startsWith('REQUIRED_FIELD_MISSING: ');
		Assert.isTrue(isMissingName, 'Wrong error: ' + failure?.errors);
		Integer numUpdated = [SELECT COUNT() FROM Account WHERE Name = 'After'];
		Assert.areEqual(1, numUpdated, 'Valid record was not updated');
	}

	@IsTest
	private static void shouldMergeRecordsThatShareAnId() {
		Account existing = new Account(Name = 'Before');
		insert existing;
		// Ex: a record-triggered flow on two opportunities of the same account, where each interview updates it:
		InvocableDml.Input first = new InvocableDml.Input();
		first.record = new Account(Id = existing?.Id, Description = 'First', Name = 'First');
		// Tests merging, not access: in USER_MODE, an org user who can't read or edit these fields fails it
		DatabaseLayerTestUtils.mockParameter('InvocableDmlSystemMode', 'true');
		first.accessLevel = 'SYSTEM_MODE';
		InvocableDml.Input second = new InvocableDml.Input();
		second.record = new Account(Id = existing?.Id, Name = 'Second', Phone = '555-0100');
		List<InvocableDml.Input> inputs = new List<InvocableDml.Input>{ first, second };

		Test.startTest();
		// The platform rejects an Id listed twice in one operation, so this only succeeds with one merged record:
		List<InvocableDml.Output> outputs = InvocableDmlUpdateRecords.invoke(inputs);
		Test.stopTest();

		InvocableDmlResult firstResult = outputs?.get(0)?.result;
		InvocableDmlResult secondResult = outputs?.get(1)?.result;
		Assert.isTrue(firstResult?.isSuccess, 'First interview failed: ' + firstResult?.errors);
		Assert.areEqual(existing?.Id, firstResult?.id, 'First result does not match its record');
		Assert.isTrue(secondResult?.isSuccess, 'Second interview failed: ' + secondResult?.errors);
		Assert.areEqual(existing?.Id, secondResult?.id, 'Second result does not match its record');
		Account updated = [SELECT Description, Name, Phone FROM Account WHERE Id = :existing.Id WITH SYSTEM_MODE];
		Assert.areEqual('First', updated?.Description, 'Lost the first record\'s field');
		Assert.areEqual('Second', updated?.Name, 'The later record did not win');
		Assert.areEqual('555-0100', updated?.Phone, 'Lost the second record\'s field');
		Boolean isPhoneSet = first?.record?.isSet(Account.Phone);
		Assert.isFalse(isPhoneSet, 'Changed an input record');
	}

	@IsTest
	private static void shouldApplyAllOptions() {
		DatabaseLayerTestUtils.mockParameter('InvocableDmlSystemMode', 'true');
		DatabaseLayer.useMockDml();
		DatabaseLayerTestUtils.initDmlAndSoqlPlugins(DatabaseLayerTestUtils.SamplePlugin.class.getName());
		InvocableDml.Input input = new InvocableDml.Input();
		input.accessLevel = 'SYSTEM_MODE';
		input.allOrNone = false;
		input.allowFieldTruncation = true;
		Id accountId = MockRecord.initRecordId(Account.SObjectType);
		input.record = new Account(Id = accountId, Name = 'Test');

		Test.startTest();
		InvocableDmlUpdateRecordsTest.invoke(input);
		Test.stopTest();

		Dml.Request request = DatabaseLayerTestUtils.DmlPluginSpy?.lastDmlRequest;
		Assert.areEqual(Dml.Operation.DO_UPDATE, request?.operation, 'Wrong operation');
		Assert.areEqual(System.AccessLevel.SYSTEM_MODE, request?.accessLevel, 'Wrong access level');
		Assert.isFalse(request?.options?.OptAllOrNone, 'Wrong OptAllOrNone');
		Assert.isTrue(request?.options?.AllowFieldTruncation, 'Wrong AllowFieldTruncation');
		List<SObject> updated = MockDml.UPDATED?.getRecords(Account.SObjectType);
		Assert.areEqual(1, updated?.size(), 'Wrong # of updated records');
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
		DatabaseLayerTestUtils.mockParameter('InvocableDmlSystemMode', 'true');
		DatabaseLayerTestUtils.mockParameter('InvocableDmlSystemModeWithoutSharing', 'false');
		DatabaseLayer.Plugins.init();
		InvocableDml.Input input = new InvocableDml.Input();
		input.accessLevel = 'SYSTEM_MODE';

		Test.startTest();
		Boolean isWithoutSharing = input?.isWithoutSharing();
		Test.stopTest();

		Assert.isFalse(isWithoutSharing, 'SYSTEM_MODE ignored sharing with the parameter set to false');
	}

	@IsTest
	private static void shouldIgnoreSharingInSystemModeWhenConfigured() {
		DatabaseLayerTestUtils.mockParameter('InvocableDmlSystemModeWithoutSharing', 'true');
		DatabaseLayer.Plugins.init();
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
	/**
	 * @description Runs the action for a single interview, since most tests need only one
	 * @param input The interview's input
	 * @return The interview's output
	 */
	private static InvocableDml.Output invoke(InvocableDml.Input input) {
		List<InvocableDml.Input> inputs = new List<InvocableDml.Input>{ input };
		return InvocableDmlUpdateRecords.invoke(inputs)?.get(0);
	}

	/**
	 * @description Activities are private by default, so another user can't see this task unless sharing is ignored
	 * @return A SYSTEM_MODE, partial-success input that renames the task
	 */
	private static InvocableDml.Input initHiddenTaskInput() {
		DatabaseLayerTestUtils.mockParameter('InvocableDmlSystemMode', 'true');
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
