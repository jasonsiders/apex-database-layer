@IsTest
private class InvocableDmlConvertLeadTest {
	private static final Integer TEST_SIZE = 200;
	private static final String CONVERTED_STATUS = [
		SELECT MasterLabel
		FROM LeadStatus
		WHERE IsConverted = TRUE
		LIMIT 1
	]
	?.MasterLabel;

	static {
		// Custom metadata actually defined in the org should not interfere with this test:
		MockCmdt.mock(DatabaseLayerParameter__mdt.SObjectType);
	}

	// **** TESTS **** //
	@IsTest
	private static void shouldConvertLeadsAndReportErrors() {
		DatabaseLayerTestUtils.mockParameter('InvocableDmlSystemMode', 'true');
		Lead validLead = DatabaseLayerTestUtils.initLead();
		Lead invalidLead = DatabaseLayerTestUtils.initLead();
		// A distinct email, so a subscriber org's unique or duplicate checks on Email don't reject the second lead:
		invalidLead.Email = 'invalid@tharsis.inc.invalid';
		List<Lead> leads = new List<Lead>{ validLead, invalidLead };
		insert as system leads;
		InvocableDmlConvertLead.Input valid = InvocableDmlConvertLeadTest.initInput(leads?.get(0)?.Id);
		// Converting in user mode would depend on the running user's FLS on Account, Contact, and Opportunity:
		valid.accessLevel = 'SYSTEM_MODE';
		valid.allOrNone = false;
		InvocableDmlConvertLead.Input invalid = InvocableDmlConvertLeadTest.initInput(leads?.get(1)?.Id);
		invalid.convertedStatus = 'Not a real status';
		List<InvocableDmlConvertLead.Input> inputs = new List<InvocableDmlConvertLead.Input>{ valid, invalid };

		Test.startTest();
		List<InvocableDmlConvertLead.Output> outputs = InvocableDmlConvertLead.invoke(inputs);
		Test.stopTest();

		InvocableDmlConvertLead.Output success = outputs?.get(0);
		InvocableDmlConvertLead.Output failure = outputs?.get(1);
		Assert.isTrue(success?.result?.isSuccess, 'Valid lead failed: ' + success?.result?.errors);
		Assert.areEqual(leads?.get(0)?.Id, success?.result?.id, 'Result does not match its lead');
		Assert.isNotNull(success?.accountId, 'No account Id');
		Assert.isNotNull(success?.contactId, 'No contact Id');
		Assert.isNotNull(success?.opportunityId, 'No opportunity Id');
		Assert.isFalse(failure?.result?.isSuccess, 'Invalid lead succeeded');
		Assert.isFalse(failure?.result?.errors?.isEmpty(), 'Failure has no errors');
		Integer numConverted = [SELECT COUNT() FROM Lead WHERE IsConverted = TRUE];
		Assert.areEqual(1, numConverted, 'Wrong # of converted leads');
	}

	@IsTest
	private static void shouldIgnoreSharingInSystemModeWhenConfigured() {
		DatabaseLayerTestUtils.mockParameter('InvocableDmlSystemModeWithoutSharing', 'true');
		DatabaseLayer.Plugins.init();
		List<InvocableDmlConvertLead.Input> inputs = InvocableDmlConvertLeadTest.initHiddenLeadInputs();
		User viewer = DatabaseLayerTestUtils.insertUser('Standard User');
		List<InvocableDmlConvertLead.Output> outputs;

		Test.startTest();
		System.runAs(viewer) {
			outputs = InvocableDmlConvertLead.invoke(inputs);
		}
		Test.stopTest();

		InvocableDmlResult result = outputs?.get(0)?.result;
		Assert.isTrue(result?.isSuccess, 'SYSTEM_MODE applied sharing: ' + result?.errors);
	}

	@IsTest
	private static void shouldApplyAllOptions() {
		DatabaseLayerTestUtils.mockParameter('InvocableDmlSystemMode', 'true');
		DatabaseLayer.useMockDml();
		DatabaseLayerTestUtils.initDmlAndSoqlPlugins(DatabaseLayerTestUtils.SamplePlugin.class.getName());
		Id leadId = MockRecord.initRecordId(Lead.SObjectType);
		Id ownerId = UserInfo.getUserId();
		InvocableDmlConvertLead.Input input = InvocableDmlConvertLeadTest.initInput(leadId);
		input.accessLevel = 'SYSTEM_MODE';
		input.allOrNone = false;
		input.allowDuplicates = true;
		input.doNotCreateOpportunity = true;
		input.opportunityName = 'Test Opportunity';
		input.overwriteLeadSource = true;
		input.ownerId = ownerId;
		input.runDuplicateRulesAsCurrentUser = true;
		input.sendNotificationEmail = true;
		List<InvocableDmlConvertLead.Input> inputs = new List<InvocableDmlConvertLead.Input>{ input };

		Test.startTest();
		InvocableDmlConvertLead.Output output = InvocableDmlConvertLead.invoke(inputs)?.get(0);
		Test.stopTest();

		Dml.Request request = DatabaseLayerTestUtils.DmlPluginSpy?.lastDmlRequest;
		Database.LeadConvert leadToConvert = request?.leadsToConvert?.get(0);
		Assert.areEqual(Dml.Operation.DO_CONVERT, request?.operation, 'Wrong operation');
		Assert.areEqual(System.AccessLevel.SYSTEM_MODE, request?.accessLevel, 'Wrong access level');
		Assert.isFalse(request?.options?.OptAllOrNone, 'Wrong OptAllOrNone');
		Assert.isTrue(request?.options?.DuplicateRuleHeader?.AllowSave, 'Wrong AllowSave');
		Assert.isTrue(request?.options?.DuplicateRuleHeader?.RunAsCurrentUser, 'Wrong RunAsCurrentUser');
		Assert.areEqual(leadId, leadToConvert?.getLeadId(), 'Wrong lead Id');
		Assert.areEqual(input?.convertedStatus, leadToConvert?.getConvertedStatus(), 'Wrong converted status');
		Assert.isTrue(leadToConvert?.isDoNotCreateOpportunity(), 'Wrong DoNotCreateOpportunity');
		Assert.areEqual('Test Opportunity', leadToConvert?.getOpportunityName(), 'Wrong opportunity name');
		Assert.isTrue(leadToConvert?.isOverwriteLeadSource(), 'Wrong OverwriteLeadSource');
		Assert.areEqual(ownerId, leadToConvert?.getOwnerId(), 'Wrong owner Id');
		Assert.isTrue(leadToConvert?.isSendNotificationEmail(), 'Wrong SendNotificationEmail');
		Assert.isNull(output?.opportunityId, 'Created an opportunity');
	}

	@IsTest
	private static void shouldBulkifyInputs() {
		DatabaseLayer.useMockDml();
		DatabaseLayerTestUtils.initDmlAndSoqlPlugins(DatabaseLayerTestUtils.SamplePlugin.class.getName());
		List<InvocableDmlConvertLead.Input> inputs = new List<InvocableDmlConvertLead.Input>{};
		for (Integer index = 0; index < TEST_SIZE; index++) {
			InvocableDmlConvertLead.Input input = InvocableDmlConvertLeadTest.initMockLeadInput();
			inputs?.add(input);
		}

		Test.startTest();
		List<InvocableDmlConvertLead.Output> outputs = InvocableDmlConvertLead.invoke(inputs);
		Test.stopTest();

		Assert.areEqual(1, DatabaseLayerTestUtils.DmlPluginSpy?.numPreCalls, 'Wrong # of DML operations');
		Assert.areEqual(TEST_SIZE, outputs?.size(), 'Wrong # of outputs');
		for (Integer index = 0; index < TEST_SIZE; index++) {
			Assert.areEqual(inputs?.get(index)?.leadId, outputs?.get(index)?.result?.id, 'Output is out of order');
		}
	}

	@IsTest
	private static void shouldDoNothingWithoutInputs() {
		DatabaseLayer.useMockDml();
		DatabaseLayerTestUtils.initDmlAndSoqlPlugins(DatabaseLayerTestUtils.SamplePlugin.class.getName());
		List<InvocableDmlConvertLead.Input> inputs = new List<InvocableDmlConvertLead.Input>{};

		Test.startTest();
		List<InvocableDmlConvertLead.Output> outputs = InvocableDmlConvertLead.invoke(inputs);
		Test.stopTest();

		Assert.areEqual(0, DatabaseLayerTestUtils.DmlPluginSpy?.numPreCalls, 'Performed DML without inputs');
		Assert.isTrue(outputs?.isEmpty(), 'Wrong outputs: ' + outputs);
	}

	@IsTest
	private static void shouldConstructEmptyOutput() {
		Test.startTest();
		// Flow constructs outputs via their no-arg constructor
		InvocableDmlConvertLead.Output output = new InvocableDmlConvertLead.Output();
		Test.stopTest();

		Assert.isFalse(output?.result?.isSuccess, 'Empty output succeeded');
	}

	// **** HELPER **** //
	/**
	 * @description Lead sharing varies by org, so this proves sharing is ignored only where leads are private
	 * Elsewhere, it covers the without-sharing path
	 * @return A SYSTEM_MODE, partial-success input that converts the lead
	 */
	private static List<InvocableDmlConvertLead.Input> initHiddenLeadInputs() {
		DatabaseLayerTestUtils.mockParameter('InvocableDmlSystemMode', 'true');
		Lead hidden = DatabaseLayerTestUtils.initLead();
		insert as system hidden;
		InvocableDmlConvertLead.Input input = InvocableDmlConvertLeadTest.initInput(hidden?.Id);
		input.accessLevel = 'SYSTEM_MODE';
		input.allOrNone = false;
		return new List<InvocableDmlConvertLead.Input>{ input };
	}

	/**
	 * @description Sets only what conversion requires, so each test sets just the options it checks
	 * @param leadId The lead to convert
	 * @return An input that converts the lead to the org's converted status
	 */
	private static InvocableDmlConvertLead.Input initInput(Id leadId) {
		InvocableDmlConvertLead.Input input = new InvocableDmlConvertLead.Input();
		input.convertedStatus = CONVERTED_STATUS;
		input.leadId = leadId;
		return input;
	}

	/**
	 * @description Converts a mock lead, for tests that check what reaches MockDml
	 * @return An input that converts a new mock lead Id
	 */
	private static InvocableDmlConvertLead.Input initMockLeadInput() {
		Id leadId = MockRecord.initRecordId(Lead.SObjectType);
		return InvocableDmlConvertLeadTest.initInput(leadId);
	}
}
