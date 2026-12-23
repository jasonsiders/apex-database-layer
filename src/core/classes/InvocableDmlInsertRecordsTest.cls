@IsTest
private class InvocableDmlInsertRecordsTest {
	private static final Integer TEST_SIZE = 200;

	static {
		// Custom metadata actually defined in the org should not interfere with this test:
		MockCmdt.mock(DatabaseLayerParameter__mdt.SObjectType);
	}

	// **** TESTS **** //
	@IsTest
	private static void shouldInsertRecordCollection() {
		DatabaseLayer.useMockDml();
		InvocableDml.Input input = new InvocableDml.Input();
		input.recordCollection = InvocableDmlInsertRecordsTest.initAccounts(3);

		Test.startTest();
		InvocableDml.Output output = InvocableDmlInsertRecordsTest.invoke(input);
		Test.stopTest();

		Assert.areEqual(3, output?.recordCollection?.size(), 'Wrong # of records');
		Assert.areEqual(3, output?.resultCollection?.size(), 'Wrong # of results');
		List<SObject> inserted = MockDml.INSERTED?.getRecords(Account.SObjectType);
		Assert.areEqual(3, inserted?.size(), 'Wrong # of inserted records');
		for (Integer index = 0; index < output?.recordCollection?.size(); index++) {
			InvocableDmlInsertRecordsTest.assertInserted(output, index);
		}
		Assert.areEqual(output?.recordCollection?.get(0), output?.record, 'Wrong single record');
		Assert.areEqual(output?.resultCollection?.get(0), output?.result, 'Wrong single result');
	}

	@IsTest
	private static void shouldInsertSingleRecord() {
		DatabaseLayer.useMockDml();
		InvocableDml.Input input = new InvocableDml.Input();
		input.record = InvocableDmlInsertRecordsTest.initAccounts(1)?.get(0);

		Test.startTest();
		InvocableDml.Output output = InvocableDmlInsertRecordsTest.invoke(input);
		Test.stopTest();

		Assert.isNotNull(output?.record?.Id, 'Record was not assigned an Id');
		Assert.areEqual(output?.record?.Id, output?.result?.id, 'Result does not match its record');
		Assert.isTrue(output?.result?.isSuccess, 'Result was not successful');
		Assert.areEqual(1, output?.recordCollection?.size(), 'Wrong # of records');
		Assert.areEqual(1, output?.resultCollection?.size(), 'Wrong # of results');
	}

	@IsTest
	private static void shouldDoNothingWithoutRecords() {
		DatabaseLayer.useMockDml();
		DatabaseLayerTestUtils.initDmlAndSoqlPlugins(DatabaseLayerTestUtils.SamplePlugin.class.getName());
		InvocableDml.Input input = new InvocableDml.Input();

		Test.startTest();
		InvocableDml.Output output = InvocableDmlInsertRecordsTest.invoke(input);
		Test.stopTest();

		Assert.areEqual(0, DatabaseLayerTestUtils.DmlPluginSpy?.numPreCalls, 'Performed DML without records');
		Assert.isNull(output?.record, 'Wrong single record');
		Assert.isNull(output?.result, 'Wrong single result');
		Assert.isTrue(output?.recordCollection?.isEmpty(), 'Wrong records: ' + output?.recordCollection);
		Assert.isTrue(output?.resultCollection?.isEmpty(), 'Wrong results: ' + output?.resultCollection);
	}

	@IsTest
	private static void shouldReportErrorsWhenNotAllOrNone() {
		InvocableDml.Input input = new InvocableDml.Input();
		input.allOrNone = false;
		// Contact.LastName is required, so the 2nd record will fail:
		input.recordCollection = new List<Contact>{ new Contact(LastName = 'Valid'), new Contact() };

		Test.startTest();
		InvocableDml.Output output = InvocableDmlInsertRecordsTest.invoke(input);
		Test.stopTest();

		InvocableDmlResult success = output?.resultCollection?.get(0);
		InvocableDmlResult failure = output?.resultCollection?.get(1);
		Assert.isTrue(success?.isSuccess, 'Valid record failed: ' + success?.errors);
		Assert.isNotNull(success?.id, 'Valid record has no Id');
		Assert.isFalse(failure?.isSuccess, 'Invalid record succeeded');
		Assert.isNull(failure?.id, 'Invalid record has an Id');
		Assert.areEqual(1, failure?.errors?.size(), 'Wrong # of errors: ' + failure?.errors);
		String error = failure?.errors?.get(0);
		Boolean hasStatusCode = error?.startsWith('REQUIRED_FIELD_MISSING: ');
		Boolean hasFieldNames = error?.endsWith(' (LastName)');
		Assert.isTrue(hasStatusCode, 'Missing status code: ' + error);
		Assert.isTrue(hasFieldNames, 'Missing field names: ' + error);
		Integer numInserted = [SELECT COUNT() FROM Contact];
		Assert.areEqual(1, numInserted, 'Wrong # of inserted contacts');
	}

	@IsTest
	private static void shouldThrowWhenAllOrNone() {
		DatabaseLayer.useMockDml();
		MockDml.shouldFail();
		InvocableDml.Input input = new InvocableDml.Input();
		input.recordCollection = InvocableDmlInsertRecordsTest.initAccounts(1);

		Test.startTest();
		try {
			InvocableDmlInsertRecordsTest.invoke(input);
			Assert.fail('Did not throw a System.DmlException');
		} catch (System.DmlException expected) {
			// As expected...
		}
		Test.stopTest();
	}

	@IsTest
	private static void shouldDefaultToUserModeAndAllOrNone() {
		DatabaseLayer.useMockDml();
		DatabaseLayerTestUtils.initDmlAndSoqlPlugins(DatabaseLayerTestUtils.SamplePlugin.class.getName());
		InvocableDml.Input input = new InvocableDml.Input();
		input.recordCollection = InvocableDmlInsertRecordsTest.initAccounts(1);

		Test.startTest();
		InvocableDmlInsertRecordsTest.invoke(input);
		Test.stopTest();

		Dml.Request request = DatabaseLayerTestUtils.DmlPluginSpy?.lastDmlRequest;
		Assert.areEqual(System.AccessLevel.USER_MODE, request?.accessLevel, 'Wrong access level');
		Assert.isTrue(request?.allOrNone, 'Wrong allOrNone');
		Assert.isFalse(request?.options?.AllowFieldTruncation, 'Wrong AllowFieldTruncation');
	}

	@IsTest
	private static void shouldApplyAllOptions() {
		DatabaseLayerTestUtils.mockParameter('InvocableDmlSystemMode', 'true');
		DatabaseLayer.useMockDml();
		DatabaseLayerTestUtils.initDmlAndSoqlPlugins(DatabaseLayerTestUtils.SamplePlugin.class.getName());
		Id assignmentRuleId = MockRecord.initRecordId(Schema.SObjectType.AssignmentRule.getSObjectType());
		InvocableDml.Input input = new InvocableDml.Input();
		input.recordCollection = InvocableDmlInsertRecordsTest.initAccounts(1);
		input.accessLevel = 'SYSTEM_MODE';
		input.allOrNone = false;
		input.allowDuplicates = true;
		input.allowFieldTruncation = true;
		input.assignmentRuleId = assignmentRuleId;
		input.localeOptions = 'en_US';
		input.runDuplicateRulesAsCurrentUser = true;
		input.triggerAutoResponseEmail = true;
		input.triggerOtherEmail = true;
		input.triggerUserEmail = true;
		input.useDefaultAssignmentRule = true;

		Test.startTest();
		InvocableDmlInsertRecordsTest.invoke(input);
		Test.stopTest();

		Dml.Request request = DatabaseLayerTestUtils.DmlPluginSpy?.lastDmlRequest;
		Database.DmlOptions options = request?.options;
		Assert.areEqual(System.AccessLevel.SYSTEM_MODE, request?.accessLevel, 'Wrong access level');
		Assert.isFalse(options?.OptAllOrNone, 'Wrong OptAllOrNone');
		Assert.isTrue(options?.AllowFieldTruncation, 'Wrong AllowFieldTruncation');
		Assert.areEqual('en_US', options?.LocaleOptions, 'Wrong LocaleOptions');
		Assert.areEqual(assignmentRuleId, options?.AssignmentRuleHeader?.AssignmentRuleId, 'Wrong AssignmentRuleId');
		Assert.isTrue(options?.AssignmentRuleHeader?.UseDefaultRule, 'Wrong UseDefaultRule');
		Assert.isTrue(options?.DuplicateRuleHeader?.AllowSave, 'Wrong AllowSave');
		Assert.isTrue(options?.DuplicateRuleHeader?.RunAsCurrentUser, 'Wrong RunAsCurrentUser');
		Assert.isTrue(options?.EmailHeader?.TriggerAutoResponseEmail, 'Wrong TriggerAutoResponseEmail');
		Assert.isTrue(options?.EmailHeader?.TriggerOtherEmail, 'Wrong TriggerOtherEmail');
		Assert.isTrue(options?.EmailHeader?.TriggerUserEmail, 'Wrong TriggerUserEmail');
	}

	@IsTest
	private static void shouldThrowOnInvalidAccessLevel() {
		DatabaseLayer.useMockDml();
		InvocableDml.Input input = new InvocableDml.Input();
		input.accessLevel = 'Not a real access level';
		input.recordCollection = InvocableDmlInsertRecordsTest.initAccounts(1);

		Test.startTest();
		try {
			InvocableDmlInsertRecordsTest.invoke(input);
			Assert.fail('Did not throw a System.IllegalArgumentException');
		} catch (System.IllegalArgumentException expected) {
			// As expected...
		}
		Test.stopTest();

		List<SObject> inserted = MockDml.INSERTED?.getRecords(Account.SObjectType);
		Assert.isTrue(inserted?.isEmpty(), 'Inserted despite the error');
	}

	@IsTest
	private static void shouldThrowOnSystemModeWithoutTheOptIn() {
		DatabaseLayer.useMockDml();
		InvocableDml.Input input = new InvocableDml.Input();
		input.accessLevel = 'SYSTEM_MODE';
		input.recordCollection = InvocableDmlInsertRecordsTest.initAccounts(1);

		Test.startTest();
		try {
			InvocableDmlInsertRecordsTest.invoke(input);
			Assert.fail('Allowed SYSTEM_MODE without the InvocableDmlSystemMode parameter');
		} catch (System.IllegalArgumentException expected) {
			// As expected...
		}
		Test.stopTest();

		List<SObject> inserted = MockDml.INSERTED?.getRecords(Account.SObjectType);
		Assert.isTrue(inserted?.isEmpty(), 'Inserted despite the error');
	}

	@IsTest
	private static void shouldBulkifyInputs() {
		DatabaseLayer.useMockDml();
		DatabaseLayerTestUtils.initDmlAndSoqlPlugins(DatabaseLayerTestUtils.SamplePlugin.class.getName());
		List<Account> accounts = InvocableDmlInsertRecordsTest.initAccounts(TEST_SIZE);
		List<InvocableDml.Input> inputs = new List<InvocableDml.Input>{};
		for (Account account : accounts) {
			InvocableDml.Input input = InvocableDmlInsertRecordsTest.initInput(account);
			inputs?.add(input);
		}

		Test.startTest();
		List<InvocableDml.Output> outputs = InvocableDmlInsertRecords.invoke(inputs);
		Test.stopTest();

		Assert.areEqual(1, DatabaseLayerTestUtils.DmlPluginSpy?.numPreCalls, 'Wrong # of DML operations');
		Assert.areEqual(TEST_SIZE, outputs?.size(), 'Wrong # of outputs');
		for (Integer index = 0; index < TEST_SIZE; index++) {
			InvocableDmlInsertRecordsTest.assertInOrder(inputs?.get(index), outputs?.get(index));
		}
	}

	@IsTest
	private static void shouldApplyFirstInputSettingsToAllInputs() {
		DatabaseLayerTestUtils.mockParameter('InvocableDmlSystemMode', 'true');
		DatabaseLayer.useMockDml();
		DatabaseLayerTestUtils.initDmlAndSoqlPlugins(DatabaseLayerTestUtils.SamplePlugin.class.getName());
		InvocableDml.Input userMode = new InvocableDml.Input();
		userMode.recordCollection = InvocableDmlInsertRecordsTest.initAccounts(2);
		InvocableDml.Input systemMode = new InvocableDml.Input();
		systemMode.accessLevel = 'SYSTEM_MODE';
		systemMode.recordCollection = InvocableDmlInsertRecordsTest.initAccounts(3);
		List<InvocableDml.Input> inputs = new List<InvocableDml.Input>{ userMode, systemMode };

		Test.startTest();
		List<InvocableDml.Output> outputs = InvocableDmlInsertRecords.invoke(inputs);
		Test.stopTest();

		Dml.Request request = DatabaseLayerTestUtils.DmlPluginSpy?.lastDmlRequest;
		Assert.areEqual(1, DatabaseLayerTestUtils.DmlPluginSpy?.numPreCalls, 'Wrong # of DML operations');
		Assert.areEqual(System.AccessLevel.USER_MODE, request?.accessLevel, 'Did not use the first input settings');
		Assert.areEqual(2, outputs?.get(0)?.resultCollection?.size(), 'Wrong # of results for the first input');
		Assert.areEqual(3, outputs?.get(1)?.resultCollection?.size(), 'Wrong # of results for the second input');
		Assert.areEqual(
			outputs?.get(1)?.recordCollection?.get(2)?.Id,
			outputs?.get(1)?.resultCollection?.get(2)?.id,
			'Result does not match its record'
		);
	}

	@IsTest
	private static void shouldConstructEmptyOutput() {
		Test.startTest();
		// Flow constructs outputs via their no-arg constructor
		InvocableDml.Output output = new InvocableDml.Output();
		Test.stopTest();

		Assert.isTrue(output?.recordCollection?.isEmpty(), 'Wrong records: ' + output?.recordCollection);
		Assert.isTrue(output?.resultCollection?.isEmpty(), 'Wrong results: ' + output?.resultCollection);
	}

	// **** HELPER **** //
	/**
	 * @description Checks that an interview's output holds its own record, with that record's result
	 * @param input The interview's input
	 * @param output The interview's output
	 */
	private static void assertInOrder(InvocableDml.Input input, InvocableDml.Output output) {
		Assert.areEqual(input?.record, output?.record, 'Output is out of order');
		Assert.areEqual(output?.record?.Id, output?.result?.id, 'Result does not match its record');
	}

	/**
	 * @description Checks that one of an output's records was inserted, and that its result matches it
	 * @param output The output
	 * @param index The record's position in the output
	 */
	private static void assertInserted(InvocableDml.Output output, Integer index) {
		SObject record = output?.recordCollection?.get(index);
		InvocableDmlResult result = output?.resultCollection?.get(index);
		Assert.isNotNull(record?.Id, 'Record was not assigned an Id');
		Assert.areEqual(record?.Id, result?.id, 'Result does not match its record');
		Assert.isTrue(result?.isSuccess, 'Result was not successful');
		Assert.isTrue(result?.errors?.isEmpty(), 'Result has errors: ' + result?.errors);
	}

	/**
	 * @description Numbered names keep the accounts distinct
	 * @param numRecords The number of accounts to build
	 * @return Unsaved accounts
	 */
	private static List<Account> initAccounts(Integer numRecords) {
		List<Account> accounts = new List<Account>{};
		for (Integer index = 0; index < numRecords; index++) {
			Account account = new Account(Name = 'Test Account #' + index);
			accounts?.add(account);
		}
		return accounts;
	}

	/**
	 * @description Builds an input for an interview with a single record
	 * @param record The interview's record
	 * @return The input
	 */
	private static InvocableDml.Input initInput(SObject record) {
		InvocableDml.Input input = new InvocableDml.Input();
		input.record = record;
		return input;
	}

	/**
	 * @description Runs the action for a single interview, since most tests need only one
	 * @param input The interview's input
	 * @return The interview's output
	 */
	private static InvocableDml.Output invoke(InvocableDml.Input input) {
		List<InvocableDml.Input> inputs = new List<InvocableDml.Input>{ input };
		return InvocableDmlInsertRecords.invoke(inputs)?.get(0);
	}
}
